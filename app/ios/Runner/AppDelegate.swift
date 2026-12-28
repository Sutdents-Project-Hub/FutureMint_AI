import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var reminders: FlutterMethodChannel?
  private var owner: String?
  private var generation = 0
  private var pendingOpenOwner: String?
  private var pendingPermission: (id: UUID, result: FlutterResult)?
  private var reminderMutations: [(@escaping () -> Void) -> Void] = []
  private var activeShare = false
  private let exportDirectory = FileManager.default.temporaryDirectory
    .appendingPathComponent("futuremint-exports", isDirectory: true)
  private let reminderPrefix = "futuremint.subscription."

  override func application(_ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    // A previous process may have been terminated while its share sheet was open.
    try? FileManager.default.removeItem(at: exportDirectory)
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(name: "futuremint/subscription-reminders",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    reminders = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      self.handleReminder(call, result: result)
    }
  }

  private func enabled(_ account: String) -> Bool {
    UserDefaults.standard.bool(forKey: "futuremint.reminders.enabled.\(account)")
  }
  private func state(_ result: @escaping FlutterResult, account: String?, expected: Int) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      DispatchQueue.main.async {
        guard expected == self.generation, account == self.owner else { result(nil); return }
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        let permission = settings.authorizationStatus == .notDetermined ? "notDetermined" : (allowed ? "authorized" : "denied")
        result(["enabled": account.map { self.enabled($0) && allowed } ?? false, "permission": permission])
      }
    }
  }
  private func removeOwned(expected: Int, completion: @escaping () -> Void) {
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { requests in
      DispatchQueue.main.async {
        guard expected == self.generation else { completion(); return }
        center.removePendingNotificationRequests(withIdentifiers: requests.filter { $0.identifier.hasPrefix(self.reminderPrefix) }.map(\.identifier))
        center.getDeliveredNotifications { notifications in
          DispatchQueue.main.async {
            guard expected == self.generation else { completion(); return }
            center.removeDeliveredNotifications(withIdentifiers: notifications.filter { $0.request.identifier.hasPrefix(self.reminderPrefix) }.map { $0.request.identifier })
            completion()
          }
        }
      }
    }
  }
  // Finish one notification mutation before starting the next. A stale add
  // must finish before a later bind or replacement removes its requests.
  private func enqueueReminderMutation(_ operation: @escaping (@escaping () -> Void) -> Void) {
    reminderMutations.append(operation)
    if reminderMutations.count == 1 { runNextReminderMutation() }
  }

  private func runNextReminderMutation() {
    guard let operation = reminderMutations.first else { return }
    operation {
      self.reminderMutations.removeFirst()
      self.runNextReminderMutation()
    }
  }

  private func cancelPendingPermission() {
    pendingPermission?.result(nil)
    pendingPermission = nil
  }

  private func shareExport(_ text: String?, result: @escaping FlutterResult) {
    guard let text, !activeShare,
      let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive }),
      var presenter = scene.windows.first(where: \.isKeyWindow)?.rootViewController else {
      result(FlutterError(code: "share_unavailable", message: "無法開啟分享", details: nil))
      return
    }
    while let presented = presenter.presentedViewController { presenter = presented }
    guard presenter.viewIfLoaded?.window != nil,
      !presenter.isBeingDismissed && !presenter.isBeingPresented else {
      result(FlutterError(code: "share_unavailable", message: "無法開啟分享", details: nil))
      return
    }
    let file = exportDirectory.appendingPathComponent("futuremint-export-\(UUID().uuidString).json")
    do {
      try FileManager.default.createDirectory(at: exportDirectory, withIntermediateDirectories: true,
        attributes: [.protectionKey: FileProtectionType.complete])
      try Data(text.utf8).write(to: file, options: [.atomic, .completeFileProtection])
    } catch {
      try? FileManager.default.removeItem(at: file)
      result(FlutterError(code: "export_write_failed", message: "無法建立匯出檔", details: nil))
      return
    }
    let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    share.completionWithItemsHandler = { [weak self] _, _, _, _ in
      DispatchQueue.main.async {
        try? FileManager.default.removeItem(at: file)
        self?.activeShare = false
      }
    }
    share.popoverPresentationController?.sourceView = presenter.view
    activeShare = true
    presenter.present(share, animated: true)
    result(nil)
  }

  private func handleReminder(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    if call.method == "shareExport" {
      shareExport(args["text"] as? String, result: result)
      return
    }
    guard let expected = args["generation"] as? Int else { result(nil); return }
    if call.method == "bind" {
      guard expected > generation else { result(nil); return }
      generation = expected
      cancelPendingPermission()
      let account = args["owner"] as? String
      owner = account
      // A deleted account must not leave its identifier behind.
      if let forget = args["forget"] as? String {
        UserDefaults.standard.removeObject(forKey: "futuremint.reminders.enabled.\(forget)")
      }
      let tapped = pendingOpenOwner
      pendingOpenOwner = nil
      enqueueReminderMutation { done in
        self.removeOwned(expected: expected) {
          self.state(result, account: account, expected: expected)
          if expected == self.generation, let tapped, tapped == account {
            self.reminders?.invokeMethod("open", arguments: tapped)
          }
          done()
        }
      }
      return
    }
    guard let account = args["owner"] as? String, account == owner,
      expected == generation else { result(nil); return }
    if call.method == "status" {
      state(result, account: account, expected: expected)
      return
    }
    if call.method == "openSettings" {
      let settingsURL: String
      if #available(iOS 16.0, *) { settingsURL = UIApplication.openNotificationSettingsURLString }
      else { settingsURL = UIApplication.openSettingsURLString }
      guard let url = URL(string: settingsURL) else { result(false); return }
      UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
      return
    }
    if call.method == "setEnabled", let value = args["enabled"] as? Bool {
      if !value {
        cancelPendingPermission()
        UserDefaults.standard.set(false, forKey: "futuremint.reminders.enabled.\(account)")
        enqueueReminderMutation { done in
          self.removeOwned(expected: expected) {
            self.state(result, account: account, expected: expected)
            done()
          }
        }
      } else {
        // Permission is requested only after the user explicitly toggles on.
        cancelPendingPermission()
        let id = UUID()
        pendingPermission = (id: id, result: result)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { allowed, _ in
          DispatchQueue.main.async {
            guard self.pendingPermission?.id == id else { return }
            self.pendingPermission = nil
            guard expected == self.generation, account == self.owner else { result(nil); return }
            UserDefaults.standard.set(allowed, forKey: "futuremint.reminders.enabled.\(account)")
            self.state(result, account: account, expected: expected)
          }
        }
      }
      return
    }
    if call.method == "replace" {
      let occurrences = args["occurrences"] as? [[String: Any]] ?? []
      enqueueReminderMutation { done in
        self.replaceReminders(occurrences, account: account, expected: expected) { response in
          result(response)
          done()
        }
      }
      return
    }
    result(FlutterMethodNotImplemented)
  }

  private func replaceReminders(_ occurrences: [[String: Any]], account: String,
    expected: Int, completion: @escaping FlutterResult) {
    removeOwned(expected: expected) {
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        DispatchQueue.main.async {
          guard expected == self.generation, account == self.owner, self.enabled(account),
            settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
          else { completion(nil); return }
          let formatter = ISO8601DateFormatter()
          formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
          let group = DispatchGroup()
          var failed = false
          for occurrence in occurrences.prefix(60) {
            guard let id = occurrence["id"] as? String, id.hasPrefix(self.reminderPrefix),
              let iso = occurrence["at"] as? String, let at = formatter.date(from: iso), at > Date()
            else { continue }
            let request = SubscriptionReminderRequest.make(identifier: id, at: at, owner: account)
            group.enter()
            UNUserNotificationCenter.current().add(request) { error in
              DispatchQueue.main.async {
                if error != nil { failed = true }
                group.leave()
              }
            }
          }
          group.notify(queue: .main) {
            if failed && expected == self.generation {
              completion(FlutterError(code: "schedule_failed", message: "本機提醒未全部建立", details: nil))
            } else {
              completion(nil)
            }
          }
        }
      }
    }
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    if notification.request.identifier.hasPrefix(reminderPrefix) {
      DispatchQueue.main.async {
        guard let account = notification.request.content.userInfo["futuremintOwner"] as? String,
          account == self.owner, self.enabled(account) else {
          completionHandler([]); return
        }
        completionHandler([.banner, .list, .sound])
      }
    } else {
      super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
    }
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void) {
    if response.notification.request.identifier.hasPrefix(reminderPrefix),
      let tappedOwner = response.notification.request.content.userInfo["futuremintOwner"] as? String {
      DispatchQueue.main.async {
        if tappedOwner == self.owner, self.enabled(tappedOwner) {
          self.reminders?.invokeMethod("open", arguments: tappedOwner)
        } else if self.generation == 0 {
          self.pendingOpenOwner = tappedOwner
        }
        completionHandler()
      }
    } else { super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler) }
  }
}

struct SubscriptionReminderRequest {
  static func make(identifier: String, at: Date, owner: String) -> UNNotificationRequest {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
    let content = UNMutableNotificationContent()
    content.title = "訂閱續訂提醒"
    content.body = "續訂前先看看最近的使用情況，再決定下一步。"
    content.sound = .default
    content.userInfo = ["futuremintOwner": owner, "route": "/subscriptions"]
    var date = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at)
    date.timeZone = calendar.timeZone
    return UNNotificationRequest(identifier: identifier, content: content,
      trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false))
  }
}
