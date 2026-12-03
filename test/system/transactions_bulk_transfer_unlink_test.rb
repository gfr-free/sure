require "application_system_test_case"

class TransactionsBulkTransferUnlinkTest < ApplicationSystemTestCase
  setup do
    @user = users(:family_admin)
    login_as @user

    @transfer = transfers(:one)
    @transfer.confirm!
    @transfer_entry = @transfer.outflow_transaction.entry
    @entry = entries(:transaction)

    if ENV["DIAG_NO_RELEASE"].present? && (tag = ReleaseHighlights.pending_tag_for(@user))
      @user.mark_release_seen!(tag)
    end
  end

  test "removes the selected transfers and keeps their transactions" do
    visit transactions_path

    select_row(@transfer_entry)

    within "#entry-selection-bar" do
      assert_selector "a[title='#{I18n.t("transactions.selection_bar.edit")}']"
      assert_selector "a[title='#{I18n.t("transactions.selection_bar.duplicate")}']"
      assert_selector "form[action='#{transactions_bulk_deletion_path}'] button"
      find("form[action='#{transactions_bulk_transfer_unlink_path}'] button").click
    end
    with_diag do
      within("#confirm-dialog") { click_on I18n.t("transactions.selection_bar.unlink_transfers") }
      assert_text "1 transfer removed", wait: 15
    end
    assert_not Transfer.exists?(@transfer.id)
    assert Entry.exists?(@transfer_entry.id)
    assert Entry.exists?(@transfer.inflow_transaction.entry.id)
  end

  test "the unlink action only shows when a transfer is selected" do
    visit transactions_path

    select_row(@entry)

    within "#entry-selection-bar" do
      assert_selector "a[title='#{I18n.t("transactions.selection_bar.edit")}']"
      assert_no_selector "form[action='#{transactions_bulk_transfer_unlink_path}']", visible: true
    end
  end

  test "deleting a mixed selection deletes the transfer with both of its transactions" do
    inflow_entry = @transfer.inflow_transaction.entry

    visit transactions_path

    select_row(@transfer_entry)
    select_row(@entry)

    find("form[action='#{transactions_bulk_deletion_path}'] button").click
    with_diag do
      within("#confirm-dialog") { click_on I18n.t("shared.custom_confirm.default_btn_text") }
      assert_text "3 transactions deleted", wait: 15
    end
    assert_not Entry.exists?(@entry.id)
    assert_not Transfer.exists?(@transfer.id)
    assert_not Entry.exists?(@transfer_entry.id)
    assert_not Entry.exists?(inflow_entry.id)
  end

  test "duplicating a transfer opens the new transfer form" do
    visit transactions_path

    select_row(@transfer_entry)
    within("#entry-selection-bar") { find("a[title='#{I18n.t("transactions.selection_bar.duplicate")}']").click }

    within "#modal" do
      assert_selector "form[action='#{transfers_path}']"
      assert_selector "input[name='transfer[amount]'][value='100.0']"
    end
  end

  DIAG_JS = <<~JS
    window.__diag = [];
    const t0 = performance.now();
    sessionStorage.setItem("__diag", "");
    const log = (m) => { const l = Math.round(performance.now() - t0) + "ms " + m; window.__diag.push(l); try { sessionStorage.setItem("__diag", sessionStorage.getItem("__diag") + l + "\\n"); } catch (e) {} };
    window.addEventListener("pagehide", () => log("pagehide"));
    window.addEventListener("beforeunload", () => log("beforeunload"));
    window.addEventListener("error", (e) => log("error " + e.message));
    document.addEventListener("turbo:reload", (e) => log("turbo:reload " + JSON.stringify(e.detail)), true);
    document.addEventListener("submit", (e) => log("submit defaultPrevented=" + e.defaultPrevented + " " + (e.target.action || "")), false);
    log("vis=" + document.visibilityState + " focus=" + document.hasFocus() + " head=" + Array.from(document.querySelectorAll("[data-turbo-track]")).map((e) => e.getAttribute("href") || e.getAttribute("src")).join(","));
    new MutationObserver((ms) => ms.forEach((m) => {
      m.addedNodes.forEach((n) => n.nodeType === 1 && log("add " + n.outerHTML.slice(0, 160).replace(/\s+/g, " ")));
      m.removedNodes.forEach((n) => n.nodeType === 1 && log("remove " + n.outerHTML.slice(0, 160).replace(/\s+/g, " ")));
    })).observe(document.getElementById("notification-tray"), { childList: true });
    ["turbo:submit-start","turbo:submit-end","turbo:before-fetch-request","turbo:before-fetch-response","turbo:visit","turbo:before-render","turbo:render","turbo:load","turbo:morph","turbo:before-stream-render","turbo:fetch-request-error","animationstart","animationend"].forEach((e) =>
      document.addEventListener(e, (ev) => {
        const d = ev.detail || {};
        const url = d.url || (d.fetchOptions && "fetch") || (d.fetchResponse && d.fetchResponse.response && d.fetchResponse.response.url) || "";
        log(e + " " + url + " " + (ev.target && ev.target.id ? "#" + ev.target.id : (ev.target && ev.target.tagName) || "") + (ev.animationName ? " " + ev.animationName : ""));
      }, true));
    new PerformanceObserver((l) => l.getEntries().forEach((en) => log("res " + en.initiatorType + " " + en.name + " start=" + Math.round(en.startTime - t0) + " dur=" + Math.round(en.duration)))).observe({ type: "resource" });
  JS

  def with_diag
    server_log = Queue.new
    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ms = -> { ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1000).round }
    subs = []
    subs << ActiveSupport::Notifications.subscribe("start_processing.action_controller") do |*, payload|
      req = payload[:request]
      flash_in = (req.session["flash"].inspect rescue "err")
      server_log << "#{ms.call}ms START #{payload[:method]} #{payload[:path]} #{payload[:controller]}##{payload[:action]} thread=#{Thread.current.object_id} session_flash=#{flash_in}"
    end
    subs << ActiveSupport::Notifications.subscribe("process_action.action_controller") do |*, payload|
      req = payload[:request]
      flash_out = (req.session["flash"].inspect rescue "err")
      server_log << "#{ms.call}ms END #{payload[:method]} #{payload[:path]} status=#{payload[:status]} location=#{payload[:location]} session_flash_after=#{flash_out}"
    end
    execute_script(DIAG_JS)
    yield
  rescue Minitest::Assertion
    begin
      puts "DIAG server:"
      puts server_log.size.times.map { server_log.pop }.join("\n")
      puts "DIAG release tag: #{ReleaseHighlights.pending_tag_for(@user).inspect} version=#{Sure.version rescue 'err'}"
      puts "DIAG #{name}"
      puts Array(evaluate_script("window.__diag")).join("\n")
      puts "DIAG session:\n" + evaluate_script("sessionStorage.getItem('__diag')").to_s
      puts "DIAG nav: " + evaluate_script("JSON.stringify(performance.getEntriesByType('navigation').map(e => ({type: e.type, name: e.name, redirectCount: e.redirectCount, start: e.startTime})))").to_s
      puts "DIAG res: " + evaluate_script("performance.getEntriesByType('resource').filter(e => !/\\.(js|css|svg|woff2?)/.test(e.name)).map(e => e.initiatorType + ' ' + e.name + ' @' + Math.round(e.startTime)).join(' | ')").to_s
      puts "DIAG head: " + evaluate_script("Array.from(document.querySelectorAll('[data-turbo-track]')).map(e => e.outerHTML).join(' ')").to_s
      puts "DIAG tray: " + evaluate_script("document.getElementById('notification-tray') && document.getElementById('notification-tray').outerHTML").to_s[0, 2000]
      puts "DIAG ua: " + evaluate_script("navigator.userAgent").to_s
    rescue => e
      puts "DIAG failed #{e.class}: #{e.message}"
    end
    raise
  ensure
    subs&.each { |sub| ActiveSupport::Notifications.unsubscribe(sub) }
  end

  private
    def select_row(entry)
      find("##{ActionView::RecordIdentifier.dom_id(entry, "selection")}").click
    end
end
