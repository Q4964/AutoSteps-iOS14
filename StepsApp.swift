import UIKit
import HealthKit
import CoreMotion
import AVFoundation

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.rootViewController = MainViewController()
        window?.makeKeyAndVisible()
        return true
    }
}

class MainViewController: UIViewController {
    private let healthStore = HKHealthStore()
    private let pedometer = CMPedometer()
    private var audioPlayer: AVAudioPlayer?
    
    private var lastSensorSteps: Int = 0
    private var totalRealSteps: Int = 0
    private var totalInjectedSteps: Int = 0
    
    // 倍率设置：真实走 1 步 + 额外写入 1.2~1.8 步 = 健康App显示 2.2~2.8 倍
    private let minExtraMultiplier: Double = 1.2
    private let maxExtraMultiplier: Double = 1.8

    private let statusLabel = UILabel()
    private let statsLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        requestPermissionsAndStart()
    }

    private func setupUI() {
        view.backgroundColor = .systemBackground
        
        statusLabel.text = "正在初始化权限..."
        statusLabel.font = .systemFont(ofSize: 20, weight: .bold)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        
        statsLabel.text = "坐着不动：步数完全静止\n起身走动：实时 2.2~2.8 倍放大\n\n请勿在多任务卡片划掉本软件"
        statsLabel.font = .systemFont(ofSize: 15, weight: .regular)
        statsLabel.textColor = .secondaryLabel
        statsLabel.textAlignment = .center
        statsLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [statusLabel, statsLabel])
        stack.axis = .vertical
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func requestPermissionsAndStart() {
        guard HKHealthStore.isHealthDataAvailable(),
              let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            statusLabel.text = "❌ 设备不支持健康数据"
            return
        }

        healthStore.requestAuthorization(toShare: [stepType], read: nil) { [weak self] success, _ in
            DispatchQueue.main.async {
                if success {
                    self?.statusLabel.text = "✅ 实时运动放大器运行中"
                    self?.statusLabel.textColor = .systemGreen
                    self?.startPedometer()
                    self?.startSilentAudioKeepAlive()
                } else {
                    self?.statusLabel.text = "⚠️ 请前往 设置-隐私-健康 允许写入步数"
                    self?.statusLabel.textColor = .systemOrange
                }
            }
        }
    }

    private func startPedometer() {
        guard CMPedometer.isStepCountingAvailable() else {
            statusLabel.text = "❌ 运动传感器不可用"
            return
        }
        
        let startDate = Date()
        lastSensorSteps = 0
        pedometer.stopUpdates()

        pedometer.startUpdates(from: startDate) { [weak self] data, error in
            guard let self = self, error == nil, let pedometerData = data else { return }
            
            let currentSteps = pedometerData.numberOfSteps.intValue
            let delta = currentSteps - self.lastSensorSteps
            
            // 每次累计走满 10 步触发一次放大写入，避免高频琐碎写入
            if delta >= 10 {
                self.lastSensorSteps = currentSteps
                self.totalRealSteps += delta
                self.writeMultipliedSteps(realDelta: delta)
            }
        }
    }

    private func writeMultipliedSteps(realDelta: Int) {
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }
        
        let multiplier = Double.random(in: minExtraMultiplier...maxExtraMultiplier)
        let extraSteps = round(Double(realDelta) * multiplier)
        guard extraSteps > 0 else { return }

        let now = Date()
        let start = Calendar.current.date(byAdding: .second, value: -30, to: now) ?? now
        let quantity = HKQuantity(unit: HKUnit.count(), doubleValue: extraSteps)
        let sample = HKQuantitySample(type: stepType, quantity: quantity, start: start, end: now, metadata: nil)

        healthStore.save(sample) { [weak self] success, _ in
            if success {
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.totalInjectedSteps += Int(extraSteps)
                    let totalDisplay = self.totalRealSteps + self.totalInjectedSteps
                    self.statsLabel.text = """
                    本次运行真实走动：\(self.totalRealSteps) 步
                    插件额外放大补写：+\(self.totalInjectedSteps) 步
                    健康App预计总计：~\(totalDisplay) 步
                    
                    （直接回桌面即可，切勿划掉后台）
                    """
                }
            }
        }
    }

    // 后台无声保活，确保锁屏装口袋里也能 24 小时监听运动传感器
    private func startSilentAudioKeepAlive() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            
            let wavData = createSilentWavData()
            audioPlayer = try AVAudioPlayer(data: wavData)
            audioPlayer?.numberOfLoops = -1
            audioPlayer?.volume = 0.01
            audioPlayer?.play()
        } catch {
            print("Audio keep-alive error: \(error)")
        }
    }

    private func createSilentWavData() -> Data {
        let sampleRate: UInt32 = 8000
        let numSamples: UInt32 = 8000
        let dataSize = numSamples * 2
        let chunkSize = 36 + dataSize
        
        var data = Data()
        data.append("RIFF".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: chunkSize.littleEndian) { Data($0) })
        data.append("WAVEfmt ".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(16).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: sampleRate.littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: (sampleRate * 2).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(2).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(16).littleEndian) { Data($0) })
        data.append("data".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: dataSize.littleEndian) { Data($0) })
        data.append(Data(count: Int(dataSize)))
        return data
    }
}
