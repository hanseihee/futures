import AppKit
import SwiftUI
import Combine
import ServiceManagement

class MenuBarController: ObservableObject {
    private var statusItem: NSStatusItem?
    private let futuresService = FuturesService()
    private var updateTimer: Timer?
    private var displayTimer: Timer?
    private var currentDisplayIndex = 0
    private var cancellables = Set<AnyCancellable>()
    private var autoSwitchEnabled = true

    // 선택된 티커들
    private var selectedTickers: Set<FuturesTicker> = [.sp500, .nasdaq, .usdkrw] {
        didSet {
            UserDefaults.standard.set(
                selectedTickers.map { $0.rawValue },
                forKey: "selectedTickers"
            )
        }
    }

    init() {
        // 저장된 설정 불러오기
        if let saved = UserDefaults.standard.array(forKey: "selectedTickers") as? [String] {
            selectedTickers = Set(saved.compactMap { FuturesTicker(rawValue: $0) })
            if selectedTickers.isEmpty {
                selectedTickers = [.sp500, .nasdaq, .usdkrw]
            }
        }

        setupMenuBar()
        setupDataObserver()
        startTimers()
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            button.title = "Loading..."
            button.action = #selector(handleButtonClick)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        // Create menu
        let menu = NSMenu()

        // Ticker selection submenu
        let displaySubmenu = NSMenu()
        for ticker in FuturesTicker.allCases {
            let item = NSMenuItem(title: ticker.displayName, action: #selector(toggleTicker(_:)), keyEquivalent: "")
            item.target = self
            item.tag = ticker.hashValue
            item.representedObject = ticker
            item.state = selectedTickers.contains(ticker) ? .on : .off
            displaySubmenu.addItem(item)
        }

        let displayItem = NSMenuItem(title: "Display", action: nil, keyEquivalent: "")
        displayItem.submenu = displaySubmenu
        menu.addItem(displayItem)

        menu.addItem(NSMenuItem.separator())

        // Auto-switch toggle
        let autoSwitchItem = NSMenuItem(title: "Auto Switch", action: #selector(toggleAutoSwitch(_:)), keyEquivalent: "")
        autoSwitchItem.target = self
        autoSwitchItem.state = autoSwitchEnabled ? .on : .off
        menu.addItem(autoSwitchItem)

        // Auto-start toggle
        let autoStartItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleAutoStart(_:)), keyEquivalent: "")
        autoStartItem.target = self
        autoStartItem.state = isAutoStartEnabled() ? .on : .off
        menu.addItem(autoStartItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    private func setupDataObserver() {
        // 데이터 변경 시 자동으로 화면 업데이트
        futuresService.$sp500Data
            .sink { [weak self] _ in
                self?.updateDisplay()
            }
            .store(in: &cancellables)

        futuresService.$nasdaqData
            .sink { [weak self] _ in
                self?.updateDisplay()
            }
            .store(in: &cancellables)

        futuresService.$usdkrwData
            .sink { [weak self] _ in
                self?.updateDisplay()
            }
            .store(in: &cancellables)
    }

    private func startTimers() {
        // 초기 데이터 로드 (즉시 실행)
        Task {
            print("🚀 Initial data fetch...")
            await futuresService.fetchFuturesData()
        }

        // 10초마다 데이터 업데이트
        updateTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task {
                await self?.futuresService.fetchFuturesData()
            }
        }

        // 5초마다 표시 전환 (자동 전환 모드일 때만)
        displayTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self = self, self.autoSwitchEnabled else { return }
            self.toggleDisplay()
        }
    }

    private func getAvailableTickers() -> [FuturesTicker] {
        return FuturesTicker.allCases.filter { selectedTickers.contains($0) }
    }

    private func toggleDisplay() {
        let available = getAvailableTickers()
        guard !available.isEmpty else { return }

        currentDisplayIndex = (currentDisplayIndex + 1) % available.count
        updateDisplay()
    }

    private func updateDisplay() {
        guard let button = statusItem?.button else { return }

        let available = getAvailableTickers()
        guard !available.isEmpty else {
            button.title = "No ticker selected"
            return
        }

        let ticker = available[currentDisplayIndex]
        let data: FuturesData?

        switch ticker {
        case .sp500:
            data = futuresService.sp500Data
        case .nasdaq:
            data = futuresService.nasdaqData
        case .usdkrw:
            data = futuresService.usdkrwData
        }

        if let data = data {
            let displayText = "\(data.displayName): \(data.formattedPrice) (\(data.formattedChangePercent))"
            print("🖥️ Display: \(displayText)")
            button.title = displayText
        } else {
            print("⏳ Still loading...")
            button.title = "Loading..."
        }
    }

    @objc private func handleButtonClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent!

        if event.type == .rightMouseUp {
            // 우클릭: 메뉴 표시
            statusItem?.menu?.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
        } else {
            // 좌클릭: 수동 전환
            toggleDisplay()
            print("👆 Manual switch")
        }
    }

    @objc private func toggleTicker(_ sender: NSMenuItem) {
        guard let ticker = sender.representedObject as? FuturesTicker else { return }

        if selectedTickers.contains(ticker) {
            // 최소 1개는 선택되어 있어야 함
            if selectedTickers.count > 1 {
                selectedTickers.remove(ticker)
                sender.state = .off
                print("✅ Disabled \(ticker.displayName)")

                // 현재 인덱스 조정
                currentDisplayIndex = 0
                updateDisplay()
            }
        } else {
            selectedTickers.insert(ticker)
            sender.state = .on
            print("✅ Enabled \(ticker.displayName)")
        }
    }

    @objc private func toggleAutoSwitch(_ sender: NSMenuItem) {
        autoSwitchEnabled.toggle()
        sender.state = autoSwitchEnabled ? .on : .off
        print("✅ Auto-switch \(autoSwitchEnabled ? "enabled" : "disabled")")
    }

    @objc private func toggleAutoStart(_ sender: NSMenuItem) {
        if #available(macOS 13.0, *) {
            do {
                if sender.state == .on {
                    // Disable auto-start
                    try SMAppService.mainApp.unregister()
                    sender.state = .off
                    print("✅ Auto-start disabled")
                } else {
                    // Enable auto-start
                    try SMAppService.mainApp.register()
                    sender.state = .on
                    print("✅ Auto-start enabled")
                }
            } catch {
                print("❌ Failed to toggle auto-start: \(error)")
            }
        } else {
            print("⚠️ Auto-start requires macOS 13.0+")
        }
    }

    private func isAutoStartEnabled() -> Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    deinit {
        updateTimer?.invalidate()
        displayTimer?.invalidate()
    }
}
