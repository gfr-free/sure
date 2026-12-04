class InviteCode < ApplicationRecord
  include Encryptable

  VALIDITY = 7.days

  # Crockford Base32: no I, L, O or U, so a code read aloud or copied by hand
  # has no look-alike characters. 28 characters carry 140 bits of randomness.
  ALPHABET = "0123456789abcdefghjkmnpqrstvwxyz".chars.freeze
  LENGTH = 28
  GROUP_SIZE = 4

  # Encrypt token if ActiveRecord encryption is configured
  if encryption_ready?
    encrypts :token, deterministic: true, downcase: true
  end

  scope :active, -> { where(arel_table[:expires_at].gt(Time.current)) }

  before_validation :generate_token, on: :create
  before_validation :set_expiry, on: :create

  validates :expires_at, presence: true

  class << self
    def claim!(token)
      if invite_code = active.find_by(token: normalize(token))
        invite_code.destroy!
        true
      end
    end

    def usable?(token)
      normalized = normalize(token)
      normalized.present? && active.exists?(token: normalized)
    end

    def generate!
      create!.token
    end

    # Accepts a code the way people pass it around: grouped with hyphens,
    # upper or lower case, with stray spaces, and with the letters Crockford
    # Base32 treats as typos of digits. Legacy 8-character hex codes contain
    # none of those letters, so they normalize to themselves.
    def normalize(token)
      token.to_s.downcase.gsub(/[\s-]/, "").tr("oil", "011")
    end

    def display_format(token)
      token.to_s.upcase.scan(/.{1,#{GROUP_SIZE}}/).join("-")
    end
  end

  def display_token
    self.class.display_format(token)
  end

  def expired?
    expires_at <= Time.current
  end

  private

    def generate_token
      return if token.present?

      loop do
        self.token = SecureRandom.alphanumeric(LENGTH, chars: ALPHABET)
        break token unless self.class.exists?(token: token)
      end
    end

    def set_expiry
      self.expires_at ||= VALIDITY.from_now
    end
end
