import Cocoa

final class NativeSplashView: NSView {
  private let iconContainer = NSView()
  private let iconView = NSImageView()
  private let titleLabel = NSTextField(labelWithString: NativeSplashView.appName)
  private let progressIndicator = NSProgressIndicator()

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    setupContent()
    applyAppearance()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    wantsLayer = true
    setupContent()
    applyAppearance()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyAppearance()
  }

  private static var appName: String {
    if let preferredLanguage = UserDefaults.standard.string(
      forKey: "flutter.smplayer:settings:preferredLanguage"
    ), preferredLanguage != "system" {
      return appName(for: preferredLanguage)
    }
    if let preferredLanguage = UserDefaults.standard.string(
      forKey: "smplayer:settings:preferredLanguage"
    ), preferredLanguage != "system" {
      return appName(for: preferredLanguage)
    }
    for language in Locale.preferredLanguages {
      if let localizedName = appNameForChineseLocale(language) {
        return localizedName
      }
    }

    let locale = Locale.current
    if locale.languageCode == "zh" {
      if locale.scriptCode == "Hant" ||
          locale.regionCode == "TW" ||
          locale.regionCode == "HK" ||
          locale.regionCode == "MO" {
        return "簡音播放器"
      }
      return "简音播放器"
    }
    return "Simple Melody Player"
  }

  private static func appName(for language: String) -> String {
    appNameForChineseLocale(language) ?? "Simple Melody Player"
  }

  private static func appNameForChineseLocale(_ language: String) -> String? {
    let normalized = language.lowercased()
    if !normalized.hasPrefix("zh") {
      return nil
    }
    if normalized.contains("hant") ||
        normalized.contains("-tw") ||
        normalized.contains("-hk") ||
        normalized.contains("-mo") {
      return "簡音播放器"
    }
    return "简音播放器"
  }

  private var isDarkAppearance: Bool {
    if let dark = NativeSplashView.savedNightModeEnabled {
      return dark
    }
    return effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
  }

  private static var savedNightModeEnabled: Bool? {
    let defaults = UserDefaults.standard
    let nightMode = defaults.string(
      forKey: "flutter.smplayer:settings:nightMode"
    ) ?? defaults.string(forKey: "smplayer:settings:nightMode")
    return switch nightMode {
    case "on":
      true
    case "never":
      false
    case "auto":
      isCurrentTimeInSavedNightRange(defaults)
    default:
      nil
    }
  }

  private static func isCurrentTimeInSavedNightRange(_ defaults: UserDefaults) -> Bool {
    let startTime = defaults.string(
      forKey: "flutter.smplayer:settings:nightModeStartTime"
    ) ?? defaults.string(forKey: "smplayer:settings:nightModeStartTime") ?? "20:00"
    let endTime = defaults.string(
      forKey: "flutter.smplayer:settings:nightModeEndTime"
    ) ?? defaults.string(forKey: "smplayer:settings:nightModeEndTime") ?? "06:00"
    let calendar = Calendar.current
    let now = Date()
    let currentMinute =
      calendar.component(.hour, from: now) * 60 +
      calendar.component(.minute, from: now)
    return isMinuteInNightRange(
      currentMinute,
      start: minuteValue(startTime),
      end: minuteValue(endTime))
  }

  private static func minuteValue(_ value: String) -> Int {
    let parts = value.split(separator: ":").map { Int($0)! }
    return parts[0] * 60 + parts[1]
  }

  private static func isMinuteInNightRange(_ current: Int, start: Int, end: Int) -> Bool {
    if start < end {
      return current >= start && current < end
    }
    return current >= start || current < end
  }

  private func setupContent() {
    let stackView = NSStackView()
    stackView.orientation = .vertical
    stackView.alignment = .centerX
    stackView.spacing = 22
    stackView.translatesAutoresizingMaskIntoConstraints = false

    iconContainer.translatesAutoresizingMaskIntoConstraints = false
    iconContainer.wantsLayer = true
    iconContainer.layer?.cornerRadius = 32
    iconContainer.layer?.masksToBounds = false

    iconView.translatesAutoresizingMaskIntoConstraints = false
    iconView.image = NativeSplashView.splashIcon
    iconView.imageScaling = .scaleProportionallyUpOrDown
    iconContainer.addSubview(iconView)

    titleLabel.font = NSFont.systemFont(ofSize: 22, weight: .semibold)
    titleLabel.alignment = .center

    progressIndicator.style = .spinning
    progressIndicator.controlSize = .regular
    progressIndicator.startAnimation(nil)

    addSubview(stackView)
    stackView.addArrangedSubview(iconContainer)
    stackView.addArrangedSubview(titleLabel)
    stackView.addArrangedSubview(progressIndicator)

    NSLayoutConstraint.activate([
      stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
      stackView.centerYAnchor.constraint(equalTo: centerYAnchor),

      iconContainer.widthAnchor.constraint(equalToConstant: 132),
      iconContainer.heightAnchor.constraint(equalToConstant: 132),

      iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
      iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: 86),
      iconView.heightAnchor.constraint(equalToConstant: 86),

      progressIndicator.widthAnchor.constraint(equalToConstant: 24),
      progressIndicator.heightAnchor.constraint(equalToConstant: 24),
    ])
  }

  private func applyAppearance() {
    let dark = isDarkAppearance
    layer?.backgroundColor = dark
      ? NSColor(calibratedRed: 0.06, green: 0.08, blue: 0.11, alpha: 1).cgColor
      : NSColor(calibratedRed: 0.97, green: 0.98, blue: 0.99, alpha: 1).cgColor
    iconContainer.layer?.backgroundColor = dark
      ? NSColor(calibratedRed: 0.09, green: 0.13, blue: 0.18, alpha: 1).cgColor
      : NSColor.white.cgColor
    iconContainer.layer?.shadowColor = dark
      ? NSColor.black.withAlphaComponent(0.52).cgColor
      : NSColor(calibratedRed: 0, green: 0.47, blue: 0.84, alpha: 0.18).cgColor
    iconContainer.layer?.shadowOpacity = 1
    iconContainer.layer?.shadowRadius = 32
    iconContainer.layer?.shadowOffset = NSSize(width: 0, height: -18)
    titleLabel.textColor = dark
      ? NSColor(calibratedRed: 0.96, green: 0.98, blue: 1, alpha: 1)
      : NSColor(calibratedRed: 0.09, green: 0.13, blue: 0.18, alpha: 1)
    progressIndicator.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
  }

  private static var splashIcon: NSImage {
    let flutterAssetPath = Bundle.main.bundleURL
      .appendingPathComponent("Contents")
      .appendingPathComponent("Frameworks")
      .appendingPathComponent("App.framework")
      .appendingPathComponent("Resources")
      .appendingPathComponent("flutter_assets")
      .appendingPathComponent("assets")
      .appendingPathComponent("branding")
      .appendingPathComponent("app-icon.png")
    return NSImage(contentsOf: flutterAssetPath) ?? NSApp.applicationIconImage
  }
}
