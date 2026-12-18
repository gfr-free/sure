# One value of the free-text custom group field, as one user sees it: the
# accounts they can access that share the value, matched the way the account
# lists group them (AccountGrouping.normalize), so "Savings" and " savings "
# are one group.
#
# Renaming or dissolving it is a bulk edit of the field. It only changes
# accounts the user may edit (owned, or shared with full control); accounts
# shared with less keep their value, as editing one by one would.
class AccountCustomGroup
  include ActiveModel::Validations

  attr_reader :user, :name, :accounts

  class << self
    # The user's custom groups, sorted by name.
    def all_for(user)
      accounts = user.accessible_accounts
                     .where.not(custom_group: nil)
                     .where.not(status: :pending_deletion)
                     .to_a
      writable_ids = Account.writable_by(user).where(id: accounts.map(&:id)).pluck(:id).to_set

      accounts.group_by { |account| AccountGrouping.normalize(account.custom_group) }
              .map { |_value, rows| new(user: user, accounts: rows, writable_ids: writable_ids) }
              .sort_by { |group| group.name.downcase }
    end

    def find_for(user, token)
      all_for(user).find { |group| group.token == token.to_s } ||
        raise(ActiveRecord::RecordNotFound, "Couldn't find custom account group #{token}")
    end
  end

  def initialize(user:, accounts:, writable_ids:)
    @user = user
    @accounts = accounts
    @writable_ids = writable_ids
    # The most common spelling, as the account lists show it.
    @name = accounts.map { |account| account.custom_group.to_s.squish }
                    .tally
                    .min_by { |value, count| [ -count, value ] }
                    .first
  end

  # Matches AccountGrouping's group key, so it is stable across requests and
  # safe in URLs and DOM ids whatever script the name is written in.
  def token
    AccountGrouping.group_key("custom_group", AccountGrouping.normalize(name)).delete_prefix("custom_group_")
  end

  def to_param
    token
  end

  def editable_accounts
    accounts.select { |account| writable_ids.include?(account.id) }
  end

  def locked_accounts
    accounts.reject { |account| writable_ids.include?(account.id) }
  end

  def editable?
    editable_accounts.any?
  end

  # Gives every editable account the new name. A name another group already
  # uses (in any case or spacing) merges the two.
  def rename(new_name)
    value = Account.normalize_value_for(:custom_group, new_name.to_s)
    if value.nil?
      errors.add(:base, I18n.t("account_custom_group.errors.blank"))
    elsif value.length > AccountGrouping::CUSTOM_GROUP_MAX_LENGTH
      errors.add(:base, I18n.t("account_custom_group.errors.too_long", count: AccountGrouping::CUSTOM_GROUP_MAX_LENGTH))
    end
    return false if errors.any?

    unless write(value)
      errors.add(:base, I18n.t("account_custom_group.errors.not_editable"))
      return false
    end

    @name = value
    true
  end

  # Clears the field on every editable account, so they move to "Not set".
  # False when no account could be changed.
  def dissolve
    write(nil)
  end

  private
    attr_reader :writable_ids

    def write(value)
      ids = editable_accounts.map(&:id)
      return false if ids.empty?

      # The write permission is checked again in the same statement, so a
      # share downgraded since the group was loaded is respected, and a write
      # that changes no account reports failure. Bumping updated_at expires the
      # cached account lists, which key on the family's latest account change.
      Account.where(id: Account.writable_by(user).where(id: ids).select(:id))
             .update_all(custom_group: value, updated_at: Time.current)
             .positive?
    end
end
