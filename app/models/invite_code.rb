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
  scope :expired, -> { where(arel_table[:expires_at].lteq(Time.current)) }

  before_validation :normalize_token
  before_validation :generate_token, on: :create
  before_validation :set_expiry, on: :create

  validates :expires_at, presence: true

  class << self
    # A single DELETE decides the claim, so two concurrent signups can never
    # both spend the same code.
    def claim!(token)
      return false unless token.is_a?(String) && token.present?

      active.where(token: normalize(token)).delete_all == 1
    end

    def usable?(token)
      return false unless token.is_a?(String)

      normalized = normalize(token)
      normalized.present? && active.exists?(token: normalized)
    end

    def generate!
      create!.token
    end

    def clean
      expired.delete_all
    end

    # Accepts a code the way people pass it around: grouped with any kind of
    # dash or space (mail and chat apps swap in Unicode variants), upper or
    # lower case, and with the letters Crockford Base32 treats as typos of
    # digits. Legacy 8-character hex codes contain none of those letters, so
    # they normalize to themselves.
    def normalize(token)
      token.to_s.downcase.tr("oil", "011").gsub(/[^0-9a-z]/, "")
    end

    def display_format(token)
      token.to_s.upcase.scan(/.{1,#{GROUP_SIZE}}/).join("-")
    end
  end

  def display_token
    self.class.display_format(token)
  end

  private

    def normalize_token
      self.token = self.class.normalize(token) if token.present?
    end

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
