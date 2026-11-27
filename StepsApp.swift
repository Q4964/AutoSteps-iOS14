import SwiftUI
import HealthKit

@main
struct StepsApp: App {
    @State private var statusText = "等待操作..."
    @State private var stepInput = "500"
    let healthStore = HKHealthStore()

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 25) {
                Text("iOS 14 静默步数助手")
                    .font(.title2).bold()
                
                Text(statusText)
                    .foregroundColor(.blue)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                TextField("输入步数", text: $stepInput)
                    .keyboardType(.numberPad)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .frame(width: 200)

                Button("手动写入步数") {
                    if let count = Double(stepInput) {
                        writeSteps(count: count)
                    }
                }
                .padding()
                .background(Color.green)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .onAppear {
                requestPermission()
            }
            .onOpenURL { url in
                // 监听 mystep://add?count=500
                if url.scheme == "mystep",
                   let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                   let countStr = components.queryItems?.first(where: { $0.name == "count" })?.value,
                   let count = Double(countStr) {
                    writeSteps(count: count)
                }
            }
        }
    }

    func requestPermission() {
        guard HKHealthStore.isHealthDataAvailable(),
              let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) else { return }
        healthStore.requestAuthorization(toShare: [stepType], read: [stepType]) { success, _ in
            DispatchQueue.main.async {
                statusText = success ? "健康权限已就绪" : "请在健康App中开启权限"
            }
        }
    }

    func writeSteps(count: Double) {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) else { return }
        let now = Date()
        // 模拟在过去 15 分钟内自然走出的步数
        let startDate = Calendar.current.date(byAdding: .minute, value: -15, to: now) ?? now
        let quantity = HKQuantity(unit: HKUnit.count(), doubleValue: count)
        // 关键：metadata 传 nil，不带 WasUserEntered 标记，微信/支付宝 100% 认可
        let sample = HKQuantitySample(type: stepType, quantity: quantity, start: startDate, end: now, metadata: nil)
        
        healthStore.save(sample) { success, error in
            DispatchQueue.main.async {
                if success {
                    statusText = "成功写入 \(Int(count)) 步！\n(\(DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .medium)))"
                } else {
                    statusText = "写入失败: \(error?.localizedDescription ?? "未知错误")"
                }
            }
        }
    }
}
