import UIKit
import HealthKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    var healthStore: HKHealthStore?
    var statusLabel: UILabel!
    var textField: UITextField!

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        let vc = UIViewController()
        vc.view.backgroundColor = .systemBackground

        let titleLabel = UILabel()
        titleLabel.text = "iOS 14 静默步数助手 v7.0"
        titleLabel.font = UIFont.boldSystemFont(ofSize: 22)
        titleLabel.textAlignment = .center

        statusLabel = UILabel()
        statusLabel.text = "界面启动成功 (v7.0)"
        statusLabel.textColor = .systemBlue
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center

        textField = UITextField()
        textField.text = "500"
        textField.borderStyle = .roundedRect
        textField.keyboardType = .numberPad
        textField.textAlignment = .center
        textField.widthAnchor.constraint(equalToConstant: 200).isActive = true
        textField.heightAnchor.constraint(equalToConstant: 44).isActive = true

        let button = UIButton(type: .system)
        button.setTitle("手动写入步数", for: .normal)
        button.backgroundColor = .systemGreen
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 18)
        button.layer.cornerRadius = 10
        button.widthAnchor.constraint(equalToConstant: 200).isActive = true
        button.heightAnchor.constraint(equalToConstant: 50).isActive = true
        button.addTarget(self, action: #selector(manualWrite), for: .touchUpInside)

        let authButton = UIButton(type: .system)
        authButton.setTitle("申请健康授权", for: .normal)
        authButton.backgroundColor = .systemBlue
        authButton.setTitleColor(.white, for: .normal)
        authButton.titleLabel?.font = UIFont.systemFont(ofSize: 16)
        authButton.layer.cornerRadius = 10
        authButton.widthAnchor.constraint(equalToConstant: 200).isActive = true
        authButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        authButton.addTarget(self, action: #selector(requestPermission), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLabel, statusLabel, textField, button, authButton])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        vc.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: vc.view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: vc.view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: vc.view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: vc.view.trailingAnchor, constant: -20)
        ])

        window?.rootViewController = vc
        window?.makeKeyAndVisible()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            self.requestPermission()
        }
        return true
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        if url.scheme == "mystep",
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let countStr = components.queryItems?.first(where: { $0.name == "count" })?.value,
           let count = Double(countStr) {
            writeSteps(count: count)
            return true
        }
        return false
    }

    @objc func requestPermission() {
        guard HKHealthStore.isHealthDataAvailable() else {
            statusLabel.text = "当前设备不支持健康数据"
            return
        }
        if self.healthStore == nil {
            self.healthStore = HKHealthStore()
        }
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }
        let types: Set<HKSampleType> = [stepType]
        self.healthStore?.requestAuthorization(toShare: types, read: types) { success, error in
            DispatchQueue.main.async {
                if success {
                    self.statusLabel.text = "健康权限已就绪 (v7.0)"
                } else {
                    self.statusLabel.text = "授权提示: \(error?.localizedDescription ?? "请在健康App中开启")"
                }
            }
        }
    }

    @objc func manualWrite() {
        window?.endEditing(true)
        if let text = textField.text, let count = Double(text), count > 0 {
            writeSteps(count: count)
        }
    }

    func writeSteps(count: Double) {
        if self.healthStore == nil && HKHealthStore.isHealthDataAvailable() {
            self.healthStore = HKHealthStore()
        }
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount),
              let store = self.healthStore else { return }
        let now = Date()
        let startDate = Calendar.current.date(byAdding: .minute, value: -15, to: now) ?? now
        let quantity = HKQuantity(unit: HKUnit.count(), doubleValue: count)
        let sample = HKQuantitySample(type: stepType, quantity: quantity, start: startDate, end: now, metadata: nil)

        store.save(sample) { success, error in
            DispatchQueue.main.async {
                if success {
                    let timeStr = DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .medium)
                    self.statusLabel.text = "成功写入 \(Int(count)) 步！\n(\(timeStr))"
                } else {
                    self.statusLabel.text = "写入失败: \(error?.localizedDescription ?? "未知错误")"
                }
            }
        }
    }
}
