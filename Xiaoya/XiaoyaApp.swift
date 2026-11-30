import SwiftUI
import BackgroundTasks

@main
struct XiaoyaApp: App {
    @StateObject private var vm = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ThemedRoot {
                RootView()
                    .environmentObject(vm)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            handleScene(phase)
        }
    }

    private func handleScene(_ phase: ScenePhase) {
        if Demo.enabled { return }
        switch phase {
        case .background:
            BackgroundRunner.schedule()
            Watchdog.scheduleStaleReminder(monitorOn: vm.monitorOn)
        case .active:
            Task { await NotifState.refresh() }
            Watchdog.notifyIfStale(monitorOn: vm.monitorOn)
            if Store.shared.monitorOn || vm.monitorOn {
                vm.toggleMonitor(true)
                vm.signNow()
            }
        default:
            break
        }
    }
}

struct RootView: View {
    @EnvironmentObject var vm: AppModel
    @StateObject private var banners = BannerCenter()
    @State private var splashDone = Demo.enabled || Demo.ciMode
    @State private var disclaimerOk = Store.shared.disclaimerAccepted

    var body: some View {
        ZStack {
            A.paper.ignoresSafeArea()

            if !disclaimerOk && !Demo.enabled {
                DisclaimerScreen(
                    onAccept: {
                        Store.shared.disclaimerAccepted = true
                        withAnimation(Motion.state) { disclaimerOk = true }
                    },
                    onExit: { exit(0) }
                )
            } else {
                HomeScreen()
            }

            if !splashDone {
                SplashOverlay()
                    .transition(.opacity)
                    .zIndex(10)
            }

            // 修复：提示条独立于启动页挂载，前台签到/提醒时随时可见
            InAppBannerHost(center: banners)
                .zIndex(20)
        }
        .onAppear {
            BackgroundRunner.register()
            Notifier.shared.install()
            Task {
                if Demo.enabled || Demo.ciMode {
                    NotifState.granted = true
                } else {
                    await NotifState.requestIfNeeded()
                    await vm.checkNotice()
                }
            }
            if !splashDone {
                Task {
                    try? await Task.sleep(nanoseconds: 1_550_000_000)
                    withAnimation(.easeOut(duration: 0.35)) { splashDone = true }
                }
            }
            Task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 30_000_000_000)
                    await MainActor.run { vm.tick &+= 1 }
                }
            }
        }
        .alert(item: $vm.notice) { n in
            Alert(title: Text(n.title.isEmpty ? "公告" : n.title),
                  message: Text(n.body),
                  dismissButton: .default(Text("知道了")))
        }
    }
}

extension Notification.Name {
    static let xyRefreshUI = Notification.Name("xyRefreshUI")
}

/// iOS 后台约束：不能常驻轮询。用 BGAppRefreshTask 抢窗口，回前台立刻补一轮。
enum BackgroundRunner {
    static let taskId = "com.signin.box.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let t = task as? BGAppRefreshTask else { return }
            handle(t)
        }
    }

    static func schedule() {
        let req = BGAppRefreshTaskRequest(identifier: taskId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task {
            let engine = SignEngine()
            let r = await engine.scanOnce { _ in }
            task.setTaskCompleted(success: r.error == nil)
        }
        task.expirationHandler = { work.cancel() }
    }
}
