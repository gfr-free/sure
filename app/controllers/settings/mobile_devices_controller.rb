class Settings::MobileDevicesController < ApplicationController
  include SignInListGuard

  def destroy
    device = Current.user.signed_in_mobile_devices.find(params[:id])

    device.sign_out!
    log_sign_out("mobile_device_signed_out", mobile_device_id: device.id)

    redirect_to settings_security_path, notice: t(".success")
  end
end
