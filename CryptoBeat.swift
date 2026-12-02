//
//  CryptoBeat.swift
//  CryptoBeat
//
//  Menu bar app showing a live Bybit price. Click the price to open a
//  dropdown where you can search and pick any Bybit spot stock (xStocks) or
//  crypto. Search only works while online. The chosen symbol is remembered.
//
//  Runs as a background agent (SMAppService) that starts at login. Built and
//  packaged by build.sh.
//

import SwiftUI
import Combine
import Network
import ServiceManagement
import os

@main
struct CryptoBeatApp: App {

    @NSApplicationDelegateAdaptor(MenuBarManager.self) var menuBarManager

    var body: some Scene {
        Settings { EmptyView() }
    }
}

// MARK: - Market Data Model

/// A Bybit spot pair quoted in USDT, e.g. GOOGLXUSDT or BTCUSDT.
struct Instrument: Identifiable, Hashable, Codable {
    let symbol: String      // "GOOGLXUSDT"
    let base: String        // "GOOGLX"
    let isStock: Bool       // Bybit symbolType == "xstocks"
    let tickSize: Double

    var id: String { symbol }

    /// Short code shown to users: tokenized stocks drop Bybit's trailing "X"
    /// (GOOGLX -> GOOGL, SPCXX -> SPCX); crypto shows the coin (BTC).
    var code: String {
        isStock && base.hasSuffix("X") ? String(base.dropLast()) : base
    }

    /// Bybit's JSON has no names, so known ones come from a small table.
    var name: String { KnownNames.table[base] ?? code }

    /// Placeholder until the instrument list has loaded.
    static func placeholder(for symbol: String) -> Instrument {
        let base = symbol.hasSuffix("USDT") ? String(symbol.dropLast(4)) : symbol
        return Instrument(symbol: symbol, base: base,
                          isStock: KnownNames.stocks.contains(base), tickSize: 0.01)
    }
}

struct Ticker: Codable {
    let price: Double
    let change24h: Double   // 0.0231 = +2.31%
    let turnover24h: Double // USDT traded in 24h, used to rank crypto
}

enum KnownNames {
    static let stocks: Set<String> = [
        "SPCXX", "GOOGLX", "AAPLX", "AMZNX", "TSLAX", "NVDAX",
        "METAX", "COINX", "CRCLX", "HOODX", "MCDX",
    ]
    static let table: [String: String] = [
        // Bybit xStocks (tokenized shares)
        "SPCXX": "SpaceX", "GOOGLX": "Google", "AAPLX": "Apple",
        "AMZNX": "Amazon", "TSLAX": "Tesla", "NVDAX": "Nvidia",
        "METAX": "Meta", "COINX": "Coinbase", "CRCLX": "Circle",
        "HOODX": "Robinhood", "MCDX": "McDonald's",
        // Well-known coins
        "BTC": "Bitcoin", "ETH": "Ethereum", "SOL": "Solana", "XRP": "XRP",
        "BNB": "BNB", "DOGE": "Dogecoin", "ADA": "Cardano", "TRX": "TRON",
        "AVAX": "Avalanche", "LINK": "Chainlink", "DOT": "Polkadot",
        "LTC": "Litecoin", "TON": "Toncoin", "SHIB": "Shiba Inu", "SUI": "Sui",
        "XLM": "Stellar", "BCH": "Bitcoin Cash", "NEAR": "NEAR Protocol",
        "APT": "Aptos", "UNI": "Uniswap", "PEPE": "Pepe", "ARB": "Arbitrum",
        "OP": "Optimism", "ATOM": "Cosmos", "USDC": "USD Coin",
        "HBAR": "Hedera", "ICP": "Internet Computer", "FIL": "Filecoin",
        "ETC": "Ethereum Classic", "MNT": "Mantle", "POL": "Polygon",
        "AAVE": "Aave", "ENA": "Ethena", "WLD": "Worldcoin", "TAO": "Bittensor",
    ]
}

// MARK: - Market Store (Bybit public API)

/// Loads prices from Bybit and tracks online state. Requests:
///   Every 10 seconds: the SELECTED symbol only (~1 KB), for the menu bar.
///   Full update (~86 KB): the symbol list + prices of ALL symbols, for the
///     dropdown. Only when 24 hours have passed since the last one, or when
///     the user clicks Refresh. Kept on disk, so restarts don't download it.
///   Choosing a symbol: its price once, straight away.
/// Opening/closing the dropdown and searching send no requests.
/// Everything that changes state runs on the main actor (SwiftUI needs that).
final class MarketStore: ObservableObject {

    static let defaultSymbol = "SPCXXUSDT"   // SpaceX
    static let selectedInterval: TimeInterval = 10
    static let fullUpdateInterval: TimeInterval = 24 * 60 * 60

    @Published private(set) var instruments: [Instrument] = []
    @Published private(set) var tickers: [String: Ticker] = [:]
    /// True only while the last price request to Bybit succeeded
    @Published private(set) var isOnline = false
    /// When the dropdown's list and prices were last downloaded
    @Published private(set) var lastFullUpdate: Date?
    @Published private(set) var isUpdatingAll = false
    @Published var selectedSymbol: String {
        didSet {
            UserDefaults.standard.set(selectedSymbol, forKey: Keys.selected)
            // Fetch the new choice now instead of showing its old price, and
            // restart the 10-second countdown so the next request isn't a
            // near-duplicate of this one
            if selectedSymbol != oldValue {
                Task { @MainActor in
                    self.startTimer()
                    await self.refreshSelected()
                }
            }
        }
    }

    private enum Keys {
        static let selected = "selectedSymbol"
        static let instruments = "cachedInstruments"
        static let tickers = "cachedTickers"
        static let lastFullUpdate = "lastFullUpdate"
    }

    private let log = Logger(subsystem: "com.crbeat.CryptoBeat", category: "network")
    private let pathMonitor = NWPathMonitor()
    /// Memory-only connection: no cookies, cache or other data saved to disk
    /// (URLSession.shared would create ~/Library/HTTPStorages/<bundle id>).
    /// Bybit's public API needs none of it.
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }()
    private var networkAvailable = true
    private var timer: Timer?

    init() {
        let defaults = UserDefaults.standard
        selectedSymbol = defaults.string(forKey: Keys.selected) ?? Self.defaultSymbol
        // Last full update, so the dropdown is ready at once (and works offline)
        if let data = defaults.data(forKey: Keys.instruments),
           let cached = try? JSONDecoder().decode([Instrument].self, from: data) {
            instruments = cached
        }
        if let data = defaults.data(forKey: Keys.tickers),
           let cached = try? JSONDecoder().decode([String: Ticker].self, from: data) {
            tickers = cached
        }
        lastFullUpdate = defaults.object(forKey: Keys.lastFullUpdate) as? Date
    }

    @MainActor
    func start() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in self?.networkChanged(path.status == .satisfied) }
        }
        pathMonitor.start(queue: .global(qos: .utility))

        Task { await tick() }
        startTimer()
    }

    /// (Re)starts the 10-second countdown
    @MainActor
    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Self.selectedInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.tick() }
        }
    }

    /// Every 10 seconds: the selected symbol, plus a full update if one is due.
    /// Uses the clock rather than a 24-hour timer, which pauses during sleep.
    @MainActor
    func tick() async {
        await refreshSelected()
        if isOnline && fullUpdateDue { await refreshAll() }
    }

    @MainActor
    var fullUpdateDue: Bool {
        guard let last = lastFullUpdate, !instruments.isEmpty, !tickers.isEmpty else { return true }
        return Date().timeIntervalSince(last) >= Self.fullUpdateInterval
    }

    @MainActor
    var selected: Instrument {
        instruments.first { $0.symbol == selectedSymbol } ?? .placeholder(for: selectedSymbol)
    }

    /// Search results: stocks (A-Z) then crypto (most traded first).
    @MainActor
    func results(for query: String) -> (stocks: [Instrument], crypto: [Instrument]) {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let matches = q.isEmpty ? instruments : instruments.filter {
            $0.code.lowercased().contains(q)
                || $0.name.lowercased().contains(q)
                || $0.symbol.lowercased().contains(q)
        }
        let stocks = matches.filter(\.isStock).sorted { $0.name < $1.name }
        let crypto = matches.filter { !$0.isStock }.sorted {
            (tickers[$0.symbol]?.turnover24h ?? 0) > (tickers[$1.symbol]?.turnover24h ?? 0)
        }
        return (stocks, crypto)
    }

    // MARK: Networking

    /// Reacts only to real changes. The monitor's first report at startup is
    /// "available" (no change), so it doesn't duplicate start()'s request.
    @MainActor
    private func networkChanged(_ available: Bool) {
        let cameBack = available && !networkAvailable
        networkAvailable = available
        if !available {
            isOnline = false
        } else if cameBack {
            Task { await tick() }
        }
    }

    /// The selected symbol only (~1 KB): menu bar + its row in the dropdown.
    @MainActor
    func refreshSelected() async {
        let symbol = selectedSymbol
        switch await fetch("tickers?category=spot&symbol=\(symbol)") {
        case .failed:
            isOnline = false
        case .rejected:
            isOnline = true   // Bybit answered, but doesn't know this symbol
        case .ok(let list):
            if let item = list.first, let ticker = Self.ticker(from: item) {
                tickers[symbol] = ticker
            }
            isOnline = true
        }
    }

    /// Full update (~86 KB): symbol list + all prices, for the dropdown.
    /// Every 24 hours, or when the user clicks Refresh.
    @MainActor
    func refreshAll() async {
        guard !isUpdatingAll else { return }
        isUpdatingAll = true
        defer { isUpdatingAll = false }

        guard case .ok(let list) = await fetch("instruments-info?category=spot&limit=1000") else {
            if !networkAvailable { isOnline = false }
            return
        }
        let parsed: [Instrument] = list.compactMap { item in
            guard let symbol = item["symbol"] as? String,
                  let base = item["baseCoin"] as? String,
                  item["quoteCoin"] as? String == "USDT",
                  item["status"] as? String == "Trading" else { return nil }
            let tick = Double((item["priceFilter"] as? [String: Any])?["tickSize"] as? String ?? "") ?? 0.01
            return Instrument(symbol: symbol, base: base,
                              isStock: item["symbolType"] as? String == "xstocks",
                              tickSize: tick)
        }

        guard case .ok(let priceList) = await fetch("tickers?category=spot") else { return }
        var prices: [String: Ticker] = [:]
        for item in priceList {
            if let symbol = item["symbol"] as? String, let ticker = Self.ticker(from: item) {
                prices[symbol] = ticker
            }
        }
        guard !parsed.isEmpty, !prices.isEmpty else { return }

        instruments = parsed
        tickers = prices
        isOnline = true
        let now = Date()
        lastFullUpdate = now
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(parsed), forKey: Keys.instruments)
        defaults.set(try? JSONEncoder().encode(prices), forKey: Keys.tickers)
        defaults.set(now, forKey: Keys.lastFullUpdate)
    }

    private static func ticker(from item: [String: Any]) -> Ticker? {
        guard let price = Double(item["lastPrice"] as? String ?? ""),
              let change = Double(item["price24hPcnt"] as? String ?? "") else { return nil }
        return Ticker(price: price, change24h: change,
                      turnover24h: Double(item["turnover24h"] as? String ?? "") ?? 0)
    }

    enum FetchResult {
        case ok([[String: Any]])
        case rejected   // Bybit answered with an error (e.g. unknown symbol)
        case failed     // no network / no answer
    }

    /// GET https://api.bybit.com/v5/market/<path> and return result.list
    private func fetch(_ path: String) async -> FetchResult {
        guard networkAvailable,
              let url = URL(string: "https://api.bybit.com/v5/market/" + path) else { return .failed }
        log.debug("GET \(path, privacy: .public)")
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .failed }
        guard json["retCode"] as? Int == 0,
              let result = json["result"] as? [String: Any],
              let list = result["list"] as? [[String: Any]] else { return .rejected }
        return .ok(list)
    }
}

// Timers fire on the main run loop and all state changes go through
// @MainActor methods, so sharing the store with those closures is safe.
extension MarketStore: @unchecked Sendable {}

// MARK: - Formatting

enum Format {
    static func price(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        // $91,204 · $298.45 · $0.1834 · $0.00001234
        let digits = value >= 1000 ? 0 : value >= 1 ? 2 : value >= 0.01 ? 4 : 8
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        return "$" + (formatter.string(from: NSNumber(value: value)) ?? "\(value)")
    }

    /// 😊2.31% / 😭0.85%
    static func change(_ value: Double) -> String {
        (value >= 0 ? "😊" : "😭") + String(format: "%.2f%%", abs(value * 100))
    }
}

// MARK: - Dropdown (search + pick)

/// Search text and keyboard highlight, shared by the view and key handling.
final class PickerState: ObservableObject {
    @Published var query = ""
    @Published var highlighted: String?
    @Published var focusRequest = 0
    // Scrolling is requested explicitly (open, search, arrow keys), never by
    // hovering: scrolling on hover moves a new row under the mouse, which
    // scrolls again, so the list keeps jumping.
    @Published var scrollRequest = 0
    var scrollSymbol: String?
    var scrollAnchor: UnitPoint?

    func scroll(to symbol: String?, anchor: UnitPoint? = nil) {
        scrollSymbol = symbol
        scrollAnchor = anchor
        scrollRequest += 1
    }
}

struct PickerView: View {

    @ObservedObject var store: MarketStore
    @ObservedObject var state: PickerState
    let version: String
    let onSelect: (Instrument) -> Void
    let onRefresh: () -> Void
    let onUninstall: () -> Void
    let onQuit: () -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            if store.isOnline {
                resultsList
            } else {
                offlineView
            }
            Divider()
            footer
        }
        .frame(width: 380, height: 460)
        .onAppear { searchFocused = store.isOnline }
        .onChange(of: state.focusRequest) { _ in searchFocused = store.isOnline }
        .onChange(of: store.isOnline) { online in if online { searchFocused = true } }
    }

    // Search only works online
    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: store.isOnline ? "magnifyingglass" : "wifi.slash")
                .foregroundStyle(.secondary)
            TextField(store.isOnline ? "Search stocks & crypto" : "Search is unavailable offline",
                      text: $state.query)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($searchFocused)
                .disabled(!store.isOnline)
            if !state.query.isEmpty && store.isOnline {
                Button { state.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }
            // Works offline too (it tries to reconnect)
            Button(action: onRefresh) { Label("Refresh", systemImage: "arrow.clockwise") }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Update all prices in this list")
                .padding(.leading, 8)   // gap from the clear (x) button
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .onChange(of: state.query) { query in
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                // Cleared search: back to the current selection
                state.highlighted = store.selectedSymbol
                state.scroll(to: store.selectedSymbol, anchor: .center)
            } else {
                let r = store.results(for: query)
                state.highlighted = (r.stocks + r.crypto).first?.symbol
                state.scroll(to: state.highlighted, anchor: .top)
            }
        }
    }

    private var resultsList: some View {
        let results = store.results(for: state.query)
        return Group {
            if store.instruments.isEmpty {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Loading symbols…").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if results.stocks.isEmpty && results.crypto.isEmpty {
                Text("No matches for “\(state.query)”")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                            if !results.stocks.isEmpty {
                                Section(header: sectionHeader("STOCKS", results.stocks.count)) {
                                    ForEach(results.stocks) { row($0) }
                                }
                            }
                            if !results.crypto.isEmpty {
                                Section(header: sectionHeader("CRYPTO", results.crypto.count)) {
                                    ForEach(results.crypto) { row($0) }
                                }
                            }
                        }
                    }
                    .onChange(of: state.scrollRequest) { _ in
                        if let symbol = state.scrollSymbol {
                            proxy.scrollTo(symbol, anchor: state.scrollAnchor)
                        }
                    }
                    .onAppear {
                        if let symbol = state.scrollSymbol {
                            proxy.scrollTo(symbol, anchor: state.scrollAnchor)
                        }
                    }
                }
            }
        }
    }

    private var offlineView: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "wifi.slash")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("You're offline").font(.headline)
            Text("Search works again when you're back online.\nThe menu bar shows the last known price.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
            row(store.selected, interactive: false)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sectionHeader(_ title: String, _ count: Int) -> some View {
        HStack {
            Text(title).font(.caption.weight(.semibold))
            Text("\(count)").font(.caption).foregroundStyle(.tertiary)
            Spacer()
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private func row(_ item: Instrument, interactive: Bool = true) -> some View {
        let ticker = store.tickers[item.symbol]
        let isSelected = item.symbol == store.selectedSymbol
        let isHighlighted = interactive && item.symbol == state.highlighted
        return HStack(spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.accentColor)
                .opacity(isSelected ? 1 : 0)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).fontWeight(.medium).lineLimit(1)
                Text(item.code).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(ticker.map { Format.price($0.price) } ?? "—").monospacedDigit()
                Text(ticker.map { Format.change($0.change24h) } ?? "").font(.caption).monospacedDigit()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(isHighlighted ? Color.accentColor.opacity(0.18) : Color.clear)
        .contentShape(Rectangle())
        .id(item.symbol)
        .onTapGesture { if interactive { onSelect(item) } }
        .onHover { inside in if inside && interactive { state.highlighted = item.symbol } }
    }

    /// "Prices as of 09:14" (the selected symbol updates live)
    private var pricesAsOf: String {
        if store.isUpdatingAll { return "Updating prices…" }
        guard let date = store.lastFullUpdate else { return "↻ to load prices" }
        let time = Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        return "Prices as of \(time)"
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button(action: onUninstall) { Label("Uninstall", systemImage: "trash") }
                .help("Uninstall CryptoBeat")
            VStack(alignment: .leading, spacing: 1) {
                Text(pricesAsOf).font(.caption).foregroundStyle(.secondary)
                Text("CryptoBeat v\(version)").font(.system(size: 9)).foregroundStyle(.tertiary)
            }
            Spacer()
            Button(action: onQuit) { Label("Quit", systemImage: "power") }
                .help("Quit CryptoBeat")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Menu Bar Manager

class MenuBarManager: NSObject, NSApplicationDelegate {

    var statusItem: NSStatusItem!
    var lastTitle: String = ""

    let store = MarketStore()
    let pickerState = PickerState()
    let popover = NSPopover()
    var keyMonitor: Any?
    var subscriptions = Set<AnyCancellable>()

    /// "2.0 (1796236634)": version and build number
    var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "2.0"
        guard let build = info?["CFBundleVersion"] as? String else { return short }
        return "\(short) (\(build))"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {

        // Commands used internally by the app and the installer scripts
        // (the process exits right after)
        let args = CommandLine.arguments
        if args.contains("--register-agent") {
            // Clean up the "Open at Login" item used by older versions
            try? SMAppService.mainApp.unregister()
            // macOS pins the agent to the code signature of the build that
            // registered it, so after an app update the old registration can't
            // start the new binary: always re-register to refresh it.
            if agentService.status == .enabled {
                try? agentService.unregister()
                // launchd removes the old job asynchronously; registering
                // before it's gone silently keeps the stale job
                for _ in 0..<50 where agentJobLoaded() {
                    Thread.sleep(forTimeInterval: 0.1)
                }
            }
            do {
                try agentService.register()
                exit(0)
            } catch {
                FileHandle.standardError.write("Failed to register agent: \(error)\n".data(using: .utf8)!)
                exit(1)
            }
        }
        if args.contains("--unregister") {
            try? agentService.unregister()
            try? SMAppService.mainApp.unregister()
            exit(0)
        }

        // Opened normally (by the installer's postinstall script): hand over to
        // the background agent, which runs the actual menu bar item.
        // "--preview" runs this copy directly, without the agent (for testing).
        if !runningAsAgent && !args.contains("--preview") {
            handOverToAgent()
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "🚀 Loading..."
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            button.target = self
            button.action = #selector(togglePicker)
        }

        setupPicker()

        // Update the menu bar whenever prices, selection or online state change
        store.$tickers
            .combineLatest(store.$isOnline, store.$selectedSymbol, store.$instruments)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateTitle() }
            .store(in: &subscriptions)

        Task { @MainActor in store.start() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    // MARK: - Menu bar title

    @MainActor
    func updateTitle() {
        let item = store.selected
        if store.isOnline, let ticker = store.tickers[item.symbol] {
            let title = "🚀 \(item.code) \(Format.price(ticker.price))  \(Format.change(ticker.change24h))"
            statusItem.button?.title = title
            lastTitle = title
        } else if !store.isOnline {
            // Offline: keep the last known price with an offline mark
            statusItem.button?.title = lastTitle.isEmpty ? "🚀 Offline" : "✈ \(lastTitle)"
        }
    }

    // MARK: - Dropdown

    func setupPicker() {
        let view = PickerView(
            store: store,
            state: pickerState,
            version: version,
            onSelect: { [weak self] item in self?.select(item) },
            onRefresh: { [weak self] in
                guard let self else { return }
                Task { @MainActor in await self.store.refreshAll() }
            },
            onUninstall: { [weak self] in
                self?.popover.performClose(nil)
                self?.uninstallApp()
            },
            onQuit: { [weak self] in self?.confirmQuit() }
        )
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []   // fixed size: don't resize while opening
        popover.contentViewController = host
        popover.contentSize = NSSize(width: 380, height: 460)
        popover.behavior = .transient   // closes when clicking elsewhere
        popover.animates = true

        // Arrow keys move, Return selects, Esc closes (while the dropdown is open)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.popover.isShown else { return event }
            switch event.keyCode {
            case 125: self.moveHighlight(by: 1); return nil    // down
            case 126: self.moveHighlight(by: -1); return nil   // up
            case 36, 76: self.selectHighlighted(); return nil  // return, enter
            case 53: self.popover.performClose(nil); return nil // esc
            default: return event
            }
        }
    }

    @objc func togglePicker() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        pickerState.query = ""
        pickerState.highlighted = store.selectedSymbol
        pickerState.scroll(to: store.selectedSymbol, anchor: .center)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        pickerState.focusRequest += 1
        if !store.isOnline {
            Task { @MainActor in await store.tick() }   // try to reconnect
        }
    }

    @MainActor
    func visibleSymbols() -> [String] {
        let results = store.results(for: pickerState.query)
        return (results.stocks + results.crypto).map(\.symbol)
    }

    func moveHighlight(by step: Int) {
        MainActor.assumeIsolated {
            guard store.isOnline else { return }
            let symbols = visibleSymbols()
            guard !symbols.isEmpty else { return }
            let current = pickerState.highlighted.flatMap { symbols.firstIndex(of: $0) } ?? -1
            let next = min(max(current + step, 0), symbols.count - 1)
            pickerState.highlighted = symbols[next]
            pickerState.scroll(to: symbols[next])
        }
    }

    func selectHighlighted() {
        MainActor.assumeIsolated {
            guard store.isOnline,
                  let symbol = pickerState.highlighted,
                  let item = store.instruments.first(where: { $0.symbol == symbol }) else { return }
            select(item)
        }
    }

    /// The app is hidden (not in Applications or Spotlight), so explain how
    /// it comes back before quitting.
    func confirmQuit() {
        popover.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Quit CryptoBeat?"
        alert.informativeText = "CryptoBeat will start again the next time you log in. "
            + "To start it sooner, run the installer again."
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            NSApplication.shared.terminate(nil)
        }
    }

    func select(_ item: Instrument) {
        MainActor.assumeIsolated {
            guard store.isOnline else { return }
            store.selectedSymbol = item.symbol
            updateTitle()
        }
        popover.performClose(nil)
    }

    // MARK: - Background Agent

    // Agent plist embedded in the app at
    // Contents/Library/LaunchAgents/com.crbeat.CryptoBeat.agent.plist
    // It shows under System Settings > General > Login Items & Extensions >
    // Background App Activity, starts at login and restarts after a crash.
    static let agentLabel = "com.crbeat.CryptoBeat.agent"
    var agentService: SMAppService { SMAppService.agent(plistName: "\(Self.agentLabel).plist") }

    // launchd sets XPC_SERVICE_NAME to the job label
    var runningAsAgent: Bool {
        ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == Self.agentLabel
    }

    func handOverToAgent() {
        // Switched off by the user in Background App Activity: respect that
        // and run this one session as a normal app (no start at login)
        if agentService.status == .requiresApproval { return }

        // Runs in the background so the menu bar item appears at once: a
        // start attempt can block for 10+ seconds (launchd's restart throttle
        // after the installer stopped the old version). Right after an install
        // or update macOS also needs up to ~30s before the new build may run
        // as the agent. Meanwhile this copy shows the price; it quits once the
        // agent has taken over.
        DispatchQueue.global(qos: .utility).async {
            if self.startAgent() { exit(0) }
            for _ in 0..<24 {
                Thread.sleep(forTimeInterval: 5)
                if self.startAgent() { exit(0) }
            }
        }
    }

    // Registers the embedded agent and starts it.
    // Returns true once the agent process is actually running.
    func startAgent() -> Bool {
        if agentRunning() { return true }

        // Register in a child process: registering from a process launched
        // via Finder/LaunchServices can pin the agent to a stale signature
        let register = Process()
        register.executableURL = Bundle.main.executableURL
        register.arguments = ["--register-agent"]
        register.standardOutput = FileHandle.nullDevice
        register.standardError = FileHandle.nullDevice
        guard (try? register.run()) != nil else { return false }
        register.waitUntilExit()
        guard agentService.status == .enabled else { return false }

        launchctl("kickstart", "gui/\(getuid())/\(Self.agentLabel)")
        for _ in 0..<20 {
            if agentRunning() { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    func agentRunning() -> Bool {
        launchctlOutput("print", "gui/\(getuid())/\(Self.agentLabel)")
            .contains("\tstate = running")
    }

    func agentJobLoaded() -> Bool {
        launchctl("print", "gui/\(getuid())/\(Self.agentLabel)") == 0
    }

    func launchctlOutput(_ args: String...) -> String {
        let p = Process()
        let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    func launchctl(_ args: String...) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    // MARK: - Uninstall

    // Removes the background agent, the app and the installer receipt.
    // The work is done by Contents/Resources/uninstall.sh (added by
    // build.sh), detached from this process because unregistering the
    // agent terminates it. Installed "for all users" (in /Library) it needs
    // an administrator password; "for me only" (in ~/Library) it doesn't.
    @objc func uninstallApp() {
        NSApp.activate(ignoringOtherApps: true)

        let userInstall = Bundle.main.bundlePath.hasPrefix(NSHomeDirectory() + "/")

        let confirm = NSAlert()
        confirm.alertStyle = .warning
        confirm.messageText = "Uninstall CryptoBeat?"
        confirm.informativeText = "CryptoBeat will be removed from your Mac and will no longer start at login."
            + (userInstall ? "" : " You will be asked for an administrator password.")
        let uninstallButton = confirm.addButton(withTitle: "Uninstall")
        uninstallButton.hasDestructiveAction = true
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        guard let script = Bundle.main.path(forResource: "uninstall", ofType: "sh") else {
            showError("The uninstaller is missing from this copy of CryptoBeat.")
            return
        }

        // Run the script in its own session (setsid): when this app exits,
        // launchd kills everything left in the agent's process group, which
        // would otherwise include the uninstaller. The detach is synchronous:
        // the launcher returns only after the child has called setsid(), so
        // exiting right after can't kill it.
        let detach = "use POSIX; pipe(R, W); if (fork()) { close W; <R>; exit 0 } "
            + "close R; POSIX::setsid(); open STDIN, q(</dev/null); "
            + "open STDOUT, q(>/dev/null); open STDERR, q(>&STDOUT); close W; exec @ARGV"

        if userInstall {
            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            launcher.arguments = ["-e", detach, "/bin/bash", script, String(getuid())]
            do {
                try launcher.run()
                launcher.waitUntilExit()
            } catch {
                showError(error.localizedDescription)
                return
            }
        } else {
            // As root. The path is fixed and contains no quotes.
            let command = "/usr/bin/perl -e '\(detach)' /bin/bash '\(script)' \(getuid())"
            let source = """
            do shell script "\(command)" ¬
                with prompt "CryptoBeat wants to uninstall itself." with administrator privileges
            """
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)

            if let error = error {
                // -128 = user clicked Cancel in the password dialog
                if (error[NSAppleScript.errorNumber] as? Int) != -128 {
                    showError(error[NSAppleScript.errorMessage] as? String ?? "Unknown error")
                }
                return
            }
        }

        // Clean exit: launchd won't restart the agent (KeepAlive only after
        // a crash), and the detached script finishes the removal
        exit(0)
    }

    func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Couldn't uninstall CryptoBeat"
        alert.informativeText = message
        alert.runModal()
    }
}
