module EnableBankingItem::Provided
  extend ActiveSupport::Concern

  # Raises an :undecryptable_certificate EnableBankingError when this process
  # cannot decrypt the stored key, whether Rails raises on the read (fallback
  # off) or hands back the ciphertext (legacy-plaintext fallback on).
  def enable_banking_provider
    return nil unless credentials_configured?

    Provider::EnableBanking.new(
      application_id: application_id,
      client_certificate: client_certificate
    )
  rescue ActiveRecord::Encryption::Errors::Decryption
    capture_undecryptable_certificate
    raise Provider::EnableBanking.undecryptable_certificate_error
  rescue Provider::EnableBanking::EnableBankingError => e
    capture_undecryptable_certificate if e.error_type == :undecryptable_certificate
    raise
  end

  # Build PSU context headers for data endpoint calls.
  # The Enable Banking API spec mandates: "either all required PSU headers or none".
  # We can only provide Psu-Ip-Address (from last_psu_ip stored at request time).
  # If the ASPSP requires other PSU headers we cannot satisfy server-side, we send none
  # to avoid a PSU_HEADER_NOT_PROVIDED error for partially-supplied headers.
  def build_psu_headers
    return {} if aspsp_required_psu_headers.blank?

    required = aspsp_required_psu_headers.map(&:downcase)

    # Only attempt to satisfy the headers if the only required one is Psu-Ip-Address
    # (the one we can populate from stored data)
    satisfiable = required.all? { |h| h == "psu-ip-address" }
    return {} unless satisfiable && public_psu_ip.present?

    { "Psu-Ip-Address" => public_psu_ip }
  end

  private
    def capture_undecryptable_certificate
      DebugLogEntry.capture(
        category: "provider_sync_error",
        level: "error",
        message: "Stored Enable Banking private key cannot be decrypted with this process's Active Record encryption keys",
        source: self.class.name,
        provider_key: "enable_banking",
        family: family,
        metadata: { enable_banking_item_id: id, error_type: "undecryptable_certificate" }
      )
    end

    # last_psu_ip is the browser's address as Rails saw it. On a self-hosted
    # instance reached over a LAN or VPN that is a private or other
    # special-purpose address, which banks reject as an invalid PSU IP, so only
    # a public one is sent.
    def public_psu_ip
      last_psu_ip if NetworkAddress.public?(last_psu_ip)
    end
end
