# Imports belong to the family, but one made from a statement is as private as
# that statement, and one that touches an account not shared with the user is
# hidden from them. Import pages look imports up through here.
module ViewableImports
  extend ActiveSupport::Concern

  private
    def viewable_imports
      Current.family.imports.viewable_by(Current.user).visible_to(Current.user)
    end
end
