# frozen_string_literal: true

require "test_helper"
require "capybara/selenium/driver_specializations/chrome_driver"

# Workaround for Chrome 158+ rejecting origin: "*" in Storage.clearDataForOrigin
# See https://github.com/teamcapybara/capybara/issues/2865
module ChromeDriverResetWorkaround
  def execute_cdp(cmd, params = {})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    delete_all_cookies
    clear_visited_local_storage if clear_all_storage?
  end

  private

  def clear_visited_local_storage
    visited_origins.each do |origin|
      execute_cdp("Storage.clearDataForOrigin", origin:, storageTypes: "local_storage")
    end
  end

  def visited_origins
    execute_cdp("Page.getNavigationHistory")["entries"]
      .filter_map { |entry| origin_of(entry["url"]) }
      .uniq
  end

  def origin_of(url)
    uri = URI.parse(url.to_s)
    return unless %w[http https].include?(uri.scheme) && uri.host

    "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
  rescue URI::InvalidURIError
    nil
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeDriverResetWorkaround)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1400] do |option|
    option.unhandled_prompt_behavior = :ignore
  end

  def self.driven_by_selenium_headful
    driven_by :selenium, using: :chrome, screen_size: [1400, 1400] do |option|
      option.unhandled_prompt_behavior = :ignore
    end
  end

  def login(email: "user@example.com", password: "averysecret")
    stub_turnstile_site_verify(request_response: "")
    visit "/login"
    fill_in "login", with: email
    click_on translate!("rodauth.login_button")
    fill_in "password", with: password
    click_on translate!("rodauth.login_button")

    assert_text translate!("rodauth.login_notice_flash")
  end

  def logout
    click_on translate!("rodauth.logout_button")
  end

  setup do
    webmmock_setup
    Capybara.app_host = "http://localhost"
    Capybara.default_max_wait_time = 10
    Capybara::Lockstep.debug = ENV.fetch("CAPYBARA_LOCKSTEP_DEBUG", false)
    setup_virtual_auth
  end

  def setup_virtual_auth
    page.driver.browser.add_virtual_authenticator(
      Selenium::WebDriver::VirtualAuthenticatorOptions.new(
        user_verified: true, # These options support login authentication using webauthn
        user_verification: true
      )
    )
  end

  def webmmock_setup
    WebMock.disable_net_connect!(
      allow_localhost: true, # allow to capybara to connect to localhost
      net_http_connect_on_start: true
    )
  end

  def create_expense
    category = create(:category_with_subcategories, account: @account)

    @account.expenses.create!(
      name: "renta departamento",
      amount: 10_000,
      category:,
      subcategory: category.subcategories.last
    )
  end
end
