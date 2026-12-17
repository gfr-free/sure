module SignInsHelper
  MOBILE_PLATFORMS = { "ios" => "iOS", "android" => "Android" }.freeze

  def session_sign_in_title(session_record)
    summary = session_record.user_agent_summary

    t("settings.sign_ins.session_title",
      browser: summary.browser || t("settings.sign_ins.unknown_browser"),
      os: summary.operating_system || t("settings.sign_ins.unknown_os"))
  end

  def session_sign_in_details(session_record, current:)
    [
      (current ? t("settings.sign_ins.active_now") : last_active_text(session_record.updated_at)),
      t("settings.sign_ins.signed_in_on", date: l(session_record.created_at.to_date, format: :long)),
      (t("settings.sign_ins.ip_network", network: session_record.masked_ip_address) if session_record.masked_ip_address)
    ].compact
  end

  def mobile_device_sign_in_details(device)
    platform = [ MOBILE_PLATFORMS[device.device_type], device.os_version.presence ].compact.join(" ")

    [
      t("settings.sign_ins.mobile_app", platform: platform.presence || t("settings.sign_ins.unknown_os")),
      (t("settings.sign_ins.app_version", version: device.app_version) if device.app_version.present?),
      (last_active_text(device.last_seen_at) if device.last_seen_at)
    ].compact
  end

  def support_session_sign_in_details(session_record)
    [
      t("settings.sign_ins.support_description"),
      last_active_text(session_record.updated_at)
    ]
  end

  def sign_out_session_button(session_record)
    sign_out_button(settings_session_path(session_record), t("settings.sign_ins.sign_out_confirm_body"))
  end

  def sign_out_mobile_device_button(device)
    sign_out_button(settings_mobile_device_path(device), t("settings.sign_ins.sign_out_app_confirm_body"))
  end

  private

    def sign_out_button(path, confirm_body)
      render DS::Button.new(
        text: t("settings.sign_ins.sign_out"),
        variant: "outline_destructive",
        size: "sm",
        href: path,
        method: :delete,
        confirm: CustomConfirm.new(
          title: t("settings.sign_ins.sign_out_confirm_title"),
          body: confirm_body,
          btn_text: t("settings.sign_ins.sign_out"),
          destructive: true
        )
      )
    end

    def last_active_text(time)
      t("settings.sign_ins.last_active", time_ago: time_ago_in_words(time))
    end
end
