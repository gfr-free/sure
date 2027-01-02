require "application_system_test_case"

class TransactionCategorySelectTest < ApplicationSystemTestCase
  setup do
    sign_in @user = users(:family_admin)
  end

  test "can create a category from the transaction form" do
    visit new_transaction_url

    assert_difference "Category.count", +1 do
      find("[data-controller='category-select'] button").click

      within "[data-controller='category-select']" do
        fill_in "Search categories", with: "Inline Test Category"

        assert_text 'Create "Inline Test Category"'
        click_button 'Create "Inline Test Category"'

        assert_selector(
          "[data-category-select-target='option'][aria-selected='true']",
          text: "Inline Test Category",
          visible: :all
        )
      end
    end

    assert Category.exists?(name: "Inline Test Category")
  end

  test "can clear a category from an existing transaction" do
    transaction = transactions(:one)
    transaction.update!(category: categories(:food_and_drink))
    entry = transaction.entry

    visit transactions_url

    page.execute_script <<~JS
      const frame = document.querySelector("turbo-frame#drawer")
      frame.src = "#{transaction_url(entry)}"
    JS

    within "turbo-frame#drawer", visible: :all do
      assert_selector "[data-controller='category-select']"

      within "[data-controller='category-select']" do
        find("button", match: :first).click
        find("button[data-category-id='']").click
      end
    end

    assert_selector(
      "##{ActionView::RecordIdentifier.dom_id(entry)}",
      text: "Uncategorized"
    )

    assert_nil transaction.reload.category_id
  end

  test "can create a subcategory from the transaction form" do
    parent = categories(:food_and_drink)
    visit new_transaction_url

    assert_difference "Category.count", +1 do
      find("[data-controller='category-select'] button").click

      within "[data-controller='category-select']" do
        fill_in "Search categories", with: "Inline Subcategory"
        click_button "Add as a subcategory…"

        assert_text 'Create "Inline Subcategory" under:'
        find("button[data-parent-id='#{parent.id}']").click

        assert_selector "[data-category-select-target='selectionContainer']", text: "Inline Subcategory"
      end
    end

    assert_equal parent, Category.find_by!(name: "Inline Subcategory").parent
  end

  test "can create a subcategory from the transaction details panel" do
    parent = categories(:food_and_drink)
    transaction = transactions(:one)
    entry = transaction.entry

    visit transactions_url

    page.execute_script <<~JS
      const frame = document.querySelector("turbo-frame#drawer")
      frame.src = "#{transaction_url(entry)}"
    JS

    within "turbo-frame#drawer", visible: :all do
      within "[data-controller='category-select']" do
        find("button", match: :first).click
        fill_in "Search categories", with: "Drawer Subcategory"
        click_button "Add as a subcategory…"
        find("button[data-parent-id='#{parent.id}']").click
      end
    end

    assert_selector "##{ActionView::RecordIdentifier.dom_id(entry)}", text: "Drawer Subcategory"

    category = Category.find_by!(name: "Drawer Subcategory")
    assert_equal parent, category.parent
    assert_equal category.id, transaction.reload.category_id
  end

  test "back from the parent picker returns to the category list" do
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Changed My Mind"
      click_button "Add as a subcategory…"
      assert_selector "[data-category-select-target='parentPicker']", visible: true

      click_button "Back"
      assert_no_selector "[data-category-select-target='parentPicker']", visible: true
      assert_button 'Create "Changed My Mind"'
    end
  end

  test "the parent picker keeps keyboard focus, and Escape steps back out" do
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Keyboard Category"
      click_button "Add as a subcategory…"
    end

    assert_equal "parentOption", active_element_attribute("data-category-select-target")

    send_escape
    assert_no_selector "[data-category-select-target='parentPicker']", visible: true
    assert_equal "search", active_element_attribute("data-category-select-target")

    send_escape
    assert_no_selector "[data-category-select-target='menu']", visible: true
    assert_equal "button", active_element_attribute("data-category-select-target")
  end

  test "Enter in the search while the parent picker is open doesn't create a top-level category" do
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Not Top Level"
      click_button "Add as a subcategory…"
    end

    assert_no_difference "Category.count" do
      page.execute_script("document.querySelector(\"[data-category-select-target='search']\").focus()")
      find("[data-category-select-target='search']").send_keys(:enter)
      assert_selector "[data-category-select-target='parentPicker']", visible: true
      assert_equal "parentOption", active_element_attribute("data-category-select-target")
    end
  end

  test "Enter in the category search picks the match while categories are locked" do
    @user.family.update!(categories_locked: true)
    visit new_transaction_url(account_id: accounts(:depository).id)
    fill_in "entry_name", with: "Locked picker"
    find("input[name='entry[amount]']").set("12.34")

    assert_no_difference "Entry.count" do
      find("[data-controller='category-select'] button").click

      within "[data-controller='category-select']" do
        fill_in "Search categories", with: "Food"
        find_field("Search categories").send_keys(:enter)

        assert_selector "[data-category-select-target='selectionContainer']", text: "Food & Drink"
      end
    end
  end

  test "Enter on a name as the list shows it picks that category instead of creating one" do
    { "en" => [ "food & drink > restaurants", "Food & Drink > Restaurants" ],
      "es" => [ "comida y bebida", "Comida y bebida" ] }.each do |locale, (typed, shown)|
      @user.update!(locale: locale)
      visit new_transaction_url
      find("[data-controller='category-select'] button").click

      assert_no_difference "Category.count" do
        within "[data-controller='category-select']" do
          find("[data-category-select-target='search']").set(typed)
          assert_selector "[role='option']", exact_text: shown
          assert_no_selector "[data-category-select-target='createForm']"
          find("[data-category-select-target='search']").send_keys(:enter)

          assert_selector "[data-category-select-target='selectionContainer']", exact_text: shown
        end
      end
    end
  end

  test "a subcategory row names its parent only while a search hides the parent's row" do
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      row = find("[role='option'][data-category-id='#{categories(:subcategory).id}']")
      assert_equal "Restaurants", row.text

      fill_in "Search categories", with: "rest"
      assert_no_selector "[role='option']", exact_text: "Food & Drink"
      assert_equal "Food & Drink > Restaurants", row.text

      # Searching for a parent also finds its subcategories.
      fill_in "Search categories", with: "Food"
      assert_selector "[role='option']", exact_text: "Food & Drink"
      assert_no_selector "[role='option']", text: "Income"
      assert_equal "Restaurants", row.text

      row.click
      assert_equal "Food & Drink > Restaurants", find("[data-category-select-target='selectionContainer']").text
    end
  end

  test "a new subcategory is listed under its parent straight away" do
    parent = categories(:food_and_drink)
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Grouped Subcategory"
      click_button "Add as a subcategory…"
      find("button[data-parent-id='#{parent.id}']").click
      # The rows stay disabled until the POST returns; give a slow request time.
      assert_selector "[data-category-select-target='selectionContainer']", text: "Grouped Subcategory", wait: 10
    end

    created = Category.find_by!(name: "Grouped Subcategory")
    group_ids = [ parent.id, *parent.subcategories.where.not(id: created.id).pluck(:id) ].map(&:to_s)
    previous_id = page.evaluate_script(<<~JS)
      document.querySelector("[data-category-select-target='option'][data-category-id='#{created.id}']")
        .previousElementSibling.dataset.categoryId
    JS
    assert_includes group_ids, previous_id
  end

  test "a failed create from the parent picker returns to the list with the error" do
    parent = categories(:food_and_drink)
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Late Duplicate"
      click_button "Add as a subcategory…"
    end

    # Someone else takes the name after the page loaded, so the server rejects it.
    Category.create!(family: parent.family, name: "Late Duplicate", color: "#e99537")

    within "[data-controller='category-select']" do
      find("button[data-parent-id='#{parent.id}']").click

      assert_selector "[role='alert']", text: "taken", wait: 10
      assert_no_selector "[data-category-select-target='parentPicker']", visible: true
    end
    assert_keyboard_back_in_search
  end

  test "a failed top-level create keeps focus in the menu" do
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Late Top Level"
    end
    Category.create!(family: users(:family_admin).family, name: "Late Top Level", color: "#e99537")

    within "[data-controller='category-select']" do
      find("[data-category-select-target='createForm']").click
      assert_selector "[role='alert']", text: "taken", wait: 10
    end
    assert_keyboard_back_in_search
  end

  test "a top-level category created inline is offered as a parent without reloading" do
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Fresh Parent"
      click_button 'Create "Fresh Parent"'
      assert_selector "[data-category-select-target='selectionContainer']", text: "Fresh Parent"
    end

    fresh_parent = Category.find_by!(name: "Fresh Parent")
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Fresh Child"
      click_button "Add as a subcategory…"
      find("button[data-parent-id='#{fresh_parent.id}']").click
      assert_selector "[data-category-select-target='selectionContainer']", text: "Fresh Child"
    end

    assert_equal fresh_parent, Category.find_by!(name: "Fresh Child").parent
  end

  # Default categories keep the name of the locale they were created in, but
  # the picker shows the name in the viewer's locale. The search has to match
  # the name on screen, or a default category can't be found by what it shows.
  test "the category search finds a default category by its translated name" do
    @user.update!(locale: "de")
    visit new_transaction_url

    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Kategorien suchen", with: "Bars"

      assert_selector "[data-category-select-target='option']:not(.hidden)", text: "Restaurants & Bars"

      # The shown name is an exact match, so the picker must not offer to
      # create a second category under the same visible name.
      fill_in "Kategorien suchen", with: "Restaurants & Bars"

      assert_selector "[data-category-select-target='option']:not(.hidden)", text: "Restaurants & Bars"
      assert_no_selector "[data-category-select-target='createForm']"

      # The stored name still finds it, so creating it again isn't offered
      # (that create would fail on the unique name).
      fill_in "Kategorien suchen", with: "Food & Drink"

      assert_selector "[data-category-select-target='option']:not(.hidden)", text: "Restaurants & Bars"
      assert_no_selector "[data-category-select-target='createForm']"
    end
  end

  test "Enter on a shown name picks the category stored under that name" do
    @user.update!(locale: "de")
    # Shown as "Restaurants & Bars" too: the default "Food & Drink" in German.
    custom = @user.family.categories.create!(name: "Restaurants & Bars", color: "#e99537", lucide_icon: "utensils")

    visit new_transaction_url

    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Kategorien suchen", with: "Restaurants & Bars"
      find_field("Kategorien suchen").send_keys(:enter)
    end

    assert_selector "[data-category-select-target='hiddenInput'][value='#{custom.id}']", visible: :all
  end

  test "the category search ignores accents and case" do
    category = @user.family.categories.create!(name: "Épicerie fine", color: "#e99537", lucide_icon: "shopping-basket")

    visit new_transaction_url

    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "epicerie"

      assert_selector "[data-category-select-target='option']:not(.hidden)", text: "Épicerie fine"

      # The same name in decomposed form (as pasted from some systems) is
      # the existing one.
      fill_in "Search categories", with: "E\u0301picerie fine"

      assert_no_selector "[data-category-select-target='createForm']"
      find_field("Search categories").send_keys(:enter)
    end

    assert_selector "[data-category-select-target='hiddenInput'][value='#{category.id}']", visible: :all
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      # A name that differs only in accents is offered for creation, but
      # Enter picks the existing category.
      fill_in "Search categories", with: "epicerie fine"

      assert_selector "[data-category-select-target='createForm']", text: 'Create "epicerie fine"'
      assert_no_difference -> { Category.count } do
        find_field("Search categories").send_keys(:enter)
        assert_selector "[data-category-select-target='hiddenInput'][value='#{category.id}']", visible: :all
      end
    end

    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "epicerie fine"

      assert_difference -> { Category.count }, 1 do
        click_button 'Create "epicerie fine"'
        assert_selector "[data-category-select-target='option']", text: "epicerie fine", visible: :all
      end
    end
  end

  test "Enter creates a new category when several differ only in accents" do
    @user.family.categories.create!(name: "Résumé", color: "#e99537", lucide_icon: "shopping-basket")
    @user.family.categories.create!(name: "Resumé", color: "#e99537", lucide_icon: "shopping-basket")

    visit new_transaction_url

    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "resume"

      assert_difference -> { Category.count }, 1 do
        find_field("Search categories").send_keys(:enter)
        assert_selector "[data-category-select-target='option']", text: "resume", visible: :all
      end
    end
  end

  test "Enter does not fold accents outside Latin script" do
    @user.family.categories.create!(name: "ハンバーガー", color: "#e99537", lucide_icon: "shopping-basket")

    visit new_transaction_url

    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      # Without the dakuten marks this is a different word, so Enter
      # creates it instead of picking the existing category.
      fill_in "Search categories", with: "ハンハーカー"

      assert_selector "[data-category-select-target='createForm']", text: 'Create "ハンハーカー"'
      assert_difference -> { Category.count }, 1 do
        find_field("Search categories").send_keys(:enter)
        assert_selector "[data-category-select-target='option']", text: "ハンハーカー", visible: :all
      end
    end
  end

  test "searching a category also lists its subcategories" do
    visit new_transaction_url
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Food"

      assert_selector "[data-category-select-target='option']", text: categories(:food_and_drink).name
      assert_selector "[data-category-select-target='option']", text: categories(:subcategory).name
      assert_no_selector "[data-category-select-target='option']", text: categories(:income).name
    end
  end

  test "searching a subcategory also lists its parent, and Enter picks the subcategory" do
    @user.family.update!(categories_locked: true)
    visit new_transaction_url(account_id: accounts(:depository).id)
    find("[data-controller='category-select'] button").click

    within "[data-controller='category-select']" do
      fill_in "Search categories", with: "Restaur"

      assert_selector "[data-category-select-target='option']", text: categories(:food_and_drink).name
      assert_selector "[data-category-select-target='option']", text: categories(:subcategory).name
      assert_no_selector "[data-category-select-target='option']", text: categories(:income).name

      find_field("Search categories").send_keys(:enter)
      assert_selector "[data-category-select-target='selectionContainer']", text: categories(:subcategory).name
    end
  end

  private
    def active_element_attribute(name)
      page.evaluate_script("document.activeElement.getAttribute('#{name}')")
    end

    def send_escape
      page.driver.browser.action.send_keys(:escape).perform
    end

    # Focus is back in the search, so Escape closes the menu, not the
    # New transaction dialog around it.
    def assert_keyboard_back_in_search
      assert_equal "search", active_element_attribute("data-category-select-target")
      send_escape
      assert_no_selector "[data-category-select-target='menu']", visible: true
      assert_selector "dialog[open]"
    end
end
