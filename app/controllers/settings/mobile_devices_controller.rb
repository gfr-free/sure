class Settings::MobileDevicesController < ApplicationController
  include SignInListGuard

  def destroy
    device = Current.user.signed_in_mobile_devices.find(params[:id])

    ActiveRecord::Base.transaction do
      device.sign_out!
      SecurityAuditLog.log_sign_out!(
        user: Current.user,
        event_type: "mobile_device_signed_out",
        request: request,
        actor: Current.true_user,
        mobile_device_id: device.id
      )
    end

    redirect_to settings_security_path, notice: t(".success")
  end
end
