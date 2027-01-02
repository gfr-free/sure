class MobileDevice < ApplicationRecord
  include Encryptable

  # Encrypt device_id if ActiveRecord encryption is configured
  if encryption_ready?
    encrypts :device_id, deterministic: true
  end

  belongs_to :user

  validates :device_id, presence: true, uniqueness: { scope: :user_id }
  validates :device_name, presence: true
  validates :device_type, presence: true, inclusion: { in: %w[ios android web] }

  before_validation :set_last_seen_at, on: :create

  CALLBACK_URL = "sureapp://oauth/callback"
  OAUTH_APPLICATION_NAME = "Sure Mobile"
  # Upper bound when following a device's tokens through refreshes, so a
  # malformed chain cannot loop forever.
  MAX_REFRESH_CHAIN = 100

  scope :active, -> { where("last_seen_at > ?", 90.days.ago) }

  def self.shared_oauth_application
    # Matches on the app's callback too and lets the oldest row win, so a
    # same-named client from dynamic registration (before names were reserved)
    # with its own redirect URI is never picked as the mobile app.
    @shared_oauth_application ||= begin
      Doorkeeper::Application.order(:created_at, :id).find_or_create_by!(name: OAUTH_APPLICATION_NAME, redirect_uri: CALLBACK_URL) do |app|
        app.scopes = "read_write"
        app.confidential = false
      end
    rescue ActiveRecord::RecordNotUnique
      Doorkeeper::Application.order(:created_at, :id).find_by!(name: OAUTH_APPLICATION_NAME, redirect_uri: CALLBACK_URL)
    end
  end

  # Every token the mobile app holds. Doorkeeper's own refresh grant at
  # /oauth/token does not copy mobile_device_id, so tokens refreshed that way
  # are found by their client instead.
  def self.oauth_access_tokens
    Doorkeeper::AccessToken.where.not(mobile_device_id: nil)
      .or(Doorkeeper::AccessToken.where(application_id: oauth_application_ids))
  end

  def self.oauth_application_ids
    Doorkeeper::Application.where(name: OAUTH_APPLICATION_NAME, redirect_uri: CALLBACK_URL).select(:id)
  end

  def self.upsert_device!(user, attrs)
    device = user.mobile_devices.find_or_initialize_by(device_id: attrs[:device_id])
    device.assign_attributes(
      device_name: attrs[:device_name],
      device_type: attrs[:device_type],
      os_version: attrs[:os_version],
      app_version: attrs[:app_version],
      last_seen_at: Time.current
    )
    device.save!
    device
  end

  def active?
    last_seen_at > 90.days.ago
  end

  def update_last_seen!
    update_column(:last_seen_at, Time.current)
  end

  def active_tokens
    Doorkeeper::AccessToken
      .where(mobile_device_id: id)
      .where(resource_owner_id: user_id)
      .where(revoked_at: nil)
      .where("expires_in IS NULL OR created_at + expires_in * interval '1 second' > ?", Time.current)
  end

  def revoke_all_tokens!
    active_tokens.update_all(revoked_at: Time.current)
  end

  # Signs the app on this device out. Unlike revoke_all_tokens!, this also
  # revokes expired access tokens, because their refresh token can still be
  # exchanged for a new one, and tokens refreshed from them through
  # Doorkeeper's /oauth/token, which carry no mobile_device_id but point back
  # through previous_refresh_token. Locks the user row like token issuing
  # does (issue_token!, the API refresh), so a refresh running at the same
  # time cannot hand out a token that survives the sign-out.
  def sign_out!
    user.with_lock do
      Doorkeeper::AccessToken
        .where(id: token_chain_ids, revoked_at: nil)
        .update_all(revoked_at: Time.current)
    end
  end

  # Issues a fresh Doorkeeper access token for this device, revoking any
  # previous tokens. Returns a hash with token details ready for an API
  # response or deep-link callback.
  #
  # This is the single choke point every mobile-token-issuing path funnels
  # through, so User#with_active_lock! (the actual authorization boundary,
  # locked immediately before minting) lives here rather than at each call
  # site. Callers may *additionally* check active? earlier for fast, friendly
  # rejection (skip an MFA/device-validation round trip, avoid a pointless
  # MobileDevice upsert) — but that's a UX optimization only and must never
  # be assumed a substitute for this check, however "obviously"
  # already-checked the user seems. Raises User::InactiveError for a
  # deactivated/concurrently-purged user, distinct from a genuine
  # ActiveRecord::RecordInvalid from Doorkeeper::AccessToken.create! itself.
  def issue_token!(password_fingerprint: nil)
    user.with_active_lock!(password_fingerprint: password_fingerprint) do
      revoke_all_tokens!

      access_token = Doorkeeper::AccessToken.create!( # pipelock:ignore Credential in URL
        application: self.class.shared_oauth_application,
        resource_owner_id: user_id,
        mobile_device_id: id,
        expires_in: 30.days.to_i,
        scopes: "read_write",
        use_refresh_token: true
      )

      {
        access_token: access_token.plaintext_token,
        refresh_token: access_token.plaintext_refresh_token,
        token_type: "Bearer",
        expires_in: access_token.expires_in,
        created_at: access_token.created_at.to_i
      }
    end
  end

  private

    # Ids of every token issued to this device, followed through the refresh
    # chain to tokens that only know the refresh token they replaced.
    def token_chain_ids
      owned = Doorkeeper::AccessToken.where(resource_owner_id: user_id)
      ids = owned.where(mobile_device_id: id).pluck(:id)
      frontier = ids

      MAX_REFRESH_CHAIN.times do
        refresh_tokens = owned.where(id: frontier).where.not(refresh_token: nil).pluck(:refresh_token)
        break if refresh_tokens.empty?

        frontier = owned.where(previous_refresh_token: refresh_tokens).where.not(id: ids).pluck(:id)
        break if frontier.empty?

        ids += frontier
      end

      ids
    end

    def set_last_seen_at
      self.last_seen_at ||= Time.current
    end
end
