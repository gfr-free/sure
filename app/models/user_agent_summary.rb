# Turns a raw User-Agent header into the browser and operating system names
# shown in the security settings' sign-in list. Only the product names are
# returned, never versions or the raw header, so the list stays readable and
# shows no more about a device than the person needs to recognise it.
#
# Order matters: many browsers also claim to be Chrome or Safari, so the more
# specific tokens are checked first.
class UserAgentSummary
  BROWSERS = [
    [ /Edg(e|A|iOS)?\//, "Edge" ],
    [ /OPR\/|Opera|OPiOS\//, "Opera" ],
    [ /SamsungBrowser\//, "Samsung Internet" ],
    [ /YaBrowser\//, "Yandex Browser" ],
    [ /UCBrowser\//, "UC Browser" ],
    [ /HuaweiBrowser\//, "Huawei Browser" ],
    [ /Vivaldi\//, "Vivaldi" ],
    [ /Firefox\/|FxiOS\//, "Firefox" ],
    [ /Chrome\/|CriOS\/|Chromium\//, "Chrome" ],
    [ /Safari\//, "Safari" ]
  ].freeze

  OPERATING_SYSTEMS = [
    [ /iPad/, "iPadOS" ],
    [ /iPhone|iPod/, "iOS" ],
    [ /Android/, "Android" ],
    [ /HarmonyOS/, "HarmonyOS" ],
    [ /CrOS/, "ChromeOS" ],
    [ /Windows/, "Windows" ],
    [ /Macintosh|Mac OS X/, "macOS" ],
    [ /Linux/, "Linux" ]
  ].freeze

  def initialize(user_agent)
    @user_agent = user_agent.to_s
  end

  def browser
    match(BROWSERS)
  end

  def operating_system
    match(OPERATING_SYSTEMS)
  end

  private

    attr_reader :user_agent

    def match(patterns)
      return nil if user_agent.blank?

      patterns.find { |pattern, _| user_agent.match?(pattern) }&.last
    end
end
