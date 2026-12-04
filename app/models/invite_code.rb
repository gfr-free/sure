class InviteCode < ApplicationRecord
  include Encryptable

  # Encrypt token if ActiveRecord encryption is configured
  if encryption_ready?
    encrypts :token, deterministic: true, downcase: true
  end

  before_validation :generate_token, on: :create

  class << self
    # A single DELETE decides the claim, so two concurrent signups can never
    # both spend the same code.
    def claim!(token)
      return false unless token.is_a?(String) && token.present?

      where(token: token.downcase).delete_all == 1
    end

    def generate!
      create!.token
    end
  end

  private

    def generate_token
      loop do
        self.token = SecureRandom.hex(4)
        break token unless self.class.exists?(token: token)
      end
    end
end
