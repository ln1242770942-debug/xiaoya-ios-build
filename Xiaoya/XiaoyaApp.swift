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
            // 回前台补查心跳（iOS 无法后台常驻，见 Watchdog 注释）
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
    @State private var splashDone = false
    @State private var disclaimerOk = Store.shared.disclaimerAccepted

    var body: some View {
        ZStack {
            A.paper.ignoresSafeArea()

            // 闸门顺序与 Android 一致：启动页 → 免责 → 登录 → 主界面
            if !disclaimerOk && !Demo.enabled {
                DisclaimerScreen(
                    onAccept: {
                        Store.shared.disclaimerAccepted = true
                        withAnimation(Motion.state) { disclaimerOk = true }
                    },
                    onExit: { exit(0) }
                )
            } else {
                // 已移除登录页：直接进主界面
                HomeScreen()
            }

            // 启动页覆盖层（3.2s，与 Android 一致）
            if !splashDone {
                SplashOverlay()
                    .transition(.opacity)
                    .zIndex(10)

            // 应用内顶部提示条（签到成功等）
            InAppBannerHost(center: banners)
                .zIndex(20)
            }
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
            // 3.2 秒后淡出启动页
            Task {
                try? await Task.sleep(nanoseconds: 3_200_000_000)
                withAnimation(.easeOut(duration: 0.42)) { splashDone = true }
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
