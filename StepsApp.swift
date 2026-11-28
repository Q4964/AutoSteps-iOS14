import UIKit
import HealthKit

// 动态库加载时自动注册监听
@_cdecl("dylib_init")
public func dylibInit() {
    NotificationCenter.default.addObserver(
        forName: UIApplication.didFinishLaunchingNotification,
        object: nil,
        queue: .main
    ) { _ in
        StepInjector.shared.setup()
    }
}

class StepInjector: NSObject {
    static let shared = StepInjector()
    let healthStore = HKHealthStore()

    func setup() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(checkClipboard),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc func checkClipboard() {
        // 当快捷指令复制 "AUTOSTEP:500" 并打开 StepsApp 时，自动静默写入并清空暗号
        if let text = UIPasteboard.general.string, text.hasPrefix("AUTOSTEP:") {
            let numStr = text.replacingOccurrences(of: "AUTOSTEP:", with: "")
            if let count = Double(numStr), count > 0 {
                UIPasteboard.general.string = "" // 立即清除剪贴板暗号，防止重复写入
                writeSteps(count: count)
            }
        }
    }

    func writeSteps(count: Double) {
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }
        let now = Date()
        // 模拟过去 15 分钟内自然走出的步数
        let startDate = Calendar.current.date(byAdding: .minute, value: -15, to: now) ?? now
        let quantity = HKQuantity(unit: HKUnit.count(), doubleValue: count)
        // 关键：metadata 传 nil，不带 WasUserEntered 标记，微信/支付宝 100% 认可
        let sample = HKQuantitySample(type: stepType, quantity: quantity, start: startDate, end: now, metadata: nil)

        healthStore.save(sample) { success, _ in
            if success {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    // 写入成功后自动返回主屏幕（保持无感）
                    UIControl().sendAction(#selector(URLSessionTask.suspend), to: UIApplication.shared, for: nil)
                }
            }
        }
    }
}
