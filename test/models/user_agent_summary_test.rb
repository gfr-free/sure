require "test_helper"

class UserAgentSummaryTest < ActiveSupport::TestCase
  {
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0" => [ "Edge", "Windows" ],
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15" => [ "Safari", "macOS" ],
    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/131.0.6778.73 Mobile/15E148 Safari/604.1" => [ "Chrome", "iOS" ],
    "Mozilla/5.0 (iPad; CPU OS 17_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/132.0 Mobile/15E148 Safari/605.1.15" => [ "Firefox", "iPadOS" ],
    "Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/26.0 Chrome/122.0.0.0 Mobile Safari/537.36" => [ "Samsung Internet", "Android" ],
    "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0" => [ "Firefox", "Linux" ],
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 YaBrowser/24.12.0.0 Safari/537.36" => [ "Yandex Browser", "Windows" ],
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 OPR/115.0.0.0" => [ "Opera", "Windows" ],
    "Mozilla/5.0 (X11; CrOS x86_64 14541.0.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" => [ "Chrome", "ChromeOS" ],
    "Mozilla/5.0 (Linux; Android 12; HarmonyOS; NOH-AN00) AppleWebKit/537.36 (KHTML, like Gecko) HuaweiBrowser/15.0 Mobile Safari/537.36" => [ "Huawei Browser", "Android" ]
  }.each do |user_agent, (browser, operating_system)|
    test "recognizes #{browser} on #{operating_system}: #{user_agent.truncate(60)}" do
      summary = UserAgentSummary.new(user_agent)

      assert_equal browser, summary.browser
      assert_equal operating_system, summary.operating_system
    end
  end

  test "returns nil for blank or unknown user agents" do
    [ nil, "", "curl/8.5.0" ].each do |user_agent|
      summary = UserAgentSummary.new(user_agent)

      assert_nil summary.browser
      assert_nil summary.operating_system
    end
  end
end
