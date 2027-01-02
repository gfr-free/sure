import { Controller } from "@hotwired/stimulus";
import { createCategory } from "utils/category_create";
import { updateChildRowNames } from "utils/child_row_names";
import {
  normalizeSearchText,
  sameNameIgnoringLatinAccents,
} from "utils/normalize_search_text";

// Whether a typed name is an existing one: exact but for case and Unicode
// form, so "Café" can be created (by click) next to "Cafe" yet a pasted
// decomposed "Café" still counts as the existing one.
const exactName = (value) => value.normalize("NFC").toLowerCase();

export default class extends Controller {
  static targets = [
    "button",
    "menu",
    "search",
    "option",
    "selectionContainer",
    "hiddenInput",
    "createForm",
    "createLabel",
    "createError",
    "emptyMessage",
    "list",
    "createAsSubcategory",
    "parentPicker",
    "parentPickerLabel",
    "parentOption",
    "parentOptionTemplate",
    "parentRows",
  ];

  static values = {
    createUrl: String,
    defaultColor: String,
    disabled: Boolean,
    autoSubmit: Boolean,
    createLabel: String,
    createErrorMessage: String,
    locked: Boolean,
    parentPickerLabel: String,
  };

  connect() {
    this.creating = false;
    this.isOpen = false;
  }

  toggle(event) {
    event.preventDefault();
    if (this.disabledValue) return;

    this.isOpen ? this.close() : this.open();
  }

  open() {
    this.isOpen = true;
    this.buttonTarget.setAttribute("aria-expanded", "true");
    this.menuTarget.classList.remove("hidden");

    this.searchTarget.value = "";
    this.filter();
    this.hideParentPicker();

    requestAnimationFrame(() => this.searchTarget.focus());
  }

  close() {
    this.isOpen = false;
    this.buttonTarget.setAttribute("aria-expanded", "false");
    this.menuTarget.classList.add("hidden");
  }

  filter() {
    this.clearCreateError();
    // Editing the name returns to the list, so the picker never shows a stale name.
    this.hideParentPicker();

    const rawQuery = this.searchTarget.value.trim();
    const query = normalizeSearchText(rawQuery);

    let exactMatch = false;
    let anyVisible = false;

    const exactQuery = exactName(rawQuery);

    this.optionTargets.forEach((option) => {
      const names = this.#optionNames(option);
      // Finding ignores accents; a query that normalizes away (a lone
      // combining mark) matches nothing.
      const matches =
        rawQuery.length === 0 ||
        (query.length > 0 &&
          names.some((name) => normalizeSearchText(name).includes(query)));

      option.classList.toggle("hidden", !matches);
      if (matches) anyVisible = true;

      // "Exists" ignores case and Unicode form but not accents, so the create
      // row still offers "Cafe" next to "Café" (Enter picks "Café" though).
      if (names.some((name) => exactName(name) === exactQuery))
        exactMatch = true;
    });

    updateChildRowNames(
      this.optionTargets,
      (option) => !option.classList.contains("hidden"),
    );

    const canCreate = !this.lockedValue && rawQuery.length > 0 && !exactMatch;

    this.createFormTarget.classList.toggle("hidden", !canCreate);
    this.createFormTarget.classList.toggle("flex", canCreate);

    if (this.hasEmptyMessageTarget) {
      this.emptyMessageTarget.classList.toggle("hidden", anyVisible || canCreate);
    }

    if (this.hasCreateAsSubcategoryTarget) {
      // Nesting needs at least one top-level category to nest under.
      const canNest = canCreate && this.parentOptionTargets.length > 0;
      this.createAsSubcategoryTarget.classList.toggle("hidden", !canNest);
      this.createAsSubcategoryTarget.classList.toggle("flex", canNest);
    }

    this.createLabelTarget.textContent =
      this.createLabelValue.replace("__CATEGORY_NAME__", rawQuery);
  }

  handleSearchKeydown(event) {
    if (event.key !== "Enter") return;

    // The search box sits inside the surrounding form, so Enter must never
    // fall through and submit it.
    event.preventDefault();

    // With the parent picker open, Enter moves into it instead of creating a
    // top-level category.
    if (this.#parentPickerOpen()) {
      this.parentOptionTargets[0]?.focus();
      return;
    }

    if (this.creating) return;

    const rawQuery = this.searchTarget.value.trim();
    if (!rawQuery) return;

    const visible = this.optionTargets.filter(
      (option) => !option.classList.contains("hidden"),
    );
    // Two categories can show the same name (a default one translated, a
    // custom one stored under that label), so the stored name wins.
    const findByName = (same) =>
      visible.find((option) => same(option.dataset.categoryStoredName)) ??
      visible.find((option) => this.#optionNames(option).some(same));
    const exactQuery = exactName(rawQuery);
    const exactMatch = findByName(
      (name) => exactName(name || "") === exactQuery,
    );
    // A name that differs only in Latin accents is still the existing one
    // for Enter; creating that near-duplicate takes a click on the create row.
    // Several such names ("Résumé", "Resumé") give no single answer, so
    // Enter then behaves as if none existed.
    const accentMatches = exactMatch
      ? []
      : visible.filter((option) =>
          this.#optionNames(option).some((name) =>
            sameNameIgnoringLatinAccents(name, rawQuery),
          ),
        );
    const accentMatch =
      exactMatch ?? (accentMatches.length === 1 ? accentMatches[0] : null);

    if (!accentMatch && !this.createFormTarget.classList.contains("hidden")) {
      this.createCategory();
      return;
    }

    const match = accentMatch ?? visible[0];
    if (!match) return;

    this.selectOption(match);
    this.close();
    this.submitForm();
  }

  // Escape from anywhere in the menu: leave the parent picker first, then
  // close the menu, keeping focus where the keyboard user can carry on.
  escape(event) {
    event.preventDefault();
    if (this.#parentPickerOpen()) {
      this.hideParentPicker(event);
      return;
    }
    this.close();
    this.buttonTarget.focus();
  }

  selectCategory(event) {
    event.preventDefault();

    const option = event.currentTarget;

    this.selectOption(option);
    this.close();
    this.submitForm();
  }

  selectOption(option) {
    const id = option.dataset.categoryId;

    this.optionTargets.forEach((candidate) => {
      const selected = candidate === option;

      candidate.setAttribute(
        "aria-selected",
        selected ? "true" : "false",
      );

      candidate.classList.toggle("bg-container-inset", selected);

      const checkIcon = candidate.querySelector(".check-icon");
      if (checkIcon) checkIcon.classList.toggle("invisible", !selected);
    });

    this.hiddenInputTarget.value = id;

    const badge = option.querySelector("[data-category-select-badge]");

    this.selectionContainerTarget.innerHTML = "";

    if (badge) {
      const selection = badge.cloneNode(true);
      selection.classList.remove("hidden");
      this.selectionContainerTarget.appendChild(selection);
    } else {
      this.selectionContainerTarget.textContent =
        option.dataset.categoryDisplayLabel;
    }

    // Dispatched after the display text above is updated, not before --
    // listeners (e.g. the transaction name preview) read the selection
    // text synchronously off this event, so firing early would hand them
    // the previous selection's label.
    this.hiddenInputTarget.dispatchEvent(new Event("change", { bubbles: true }));
  }

  showParentPicker(event) {
    event?.preventDefault();
    if (!this.hasParentPickerTarget) return;

    const name = this.searchTarget.value.trim();
    if (!name) return;

    this.parentPickerLabelTarget.textContent =
      this.parentPickerLabelValue.replace("__CATEGORY_NAME__", name);

    this.listTarget.classList.add("hidden");
    this.parentPickerTarget.classList.remove("hidden");
    this.parentPickerTarget.classList.add("flex");

    // The button that opened the picker is now hidden; move focus into it.
    this.parentOptionTargets[0]?.focus();
  }

  // From Back or Escape (an event) focus returns to the search; when filter()
  // or open() reset the picker, focus is left alone.
  hideParentPicker(event) {
    event?.preventDefault();
    if (!this.hasParentPickerTarget) return;

    const wasOpen = this.#parentPickerOpen();
    this.parentPickerTarget.classList.add("hidden");
    this.parentPickerTarget.classList.remove("flex");
    this.listTarget.classList.remove("hidden");

    if (event && wasOpen) this.searchTarget.focus();
  }

  createUnderParent(event) {
    event.preventDefault();
    this.#create(event.currentTarget.dataset.parentId);
  }

  createCategory(event) {
    event?.preventDefault();
    this.#create(null);
  }

  async #create(parentId) {
    if (this.creating || this.lockedValue) return;

    const name = this.searchTarget.value.trim();
    if (!name) return;

    this.creating = true;
    this.#setCreating(true);
    this.clearCreateError();

    try {
      const { category, error } = await createCategory({
        url: this.createUrlValue,
        name,
        color: this.defaultColorValue,
        parentId,
      });

      if (!category) {
        this.hideParentPicker();
        this.showCreateError(error);
        // The row that was clicked is disabled during the request, so focus
        // has fallen to the page, where Escape would close the surrounding
        // dialog. Put it back where the name can be fixed or retried.
        this.searchTarget.focus();
        return;
      }

      // A subcategory goes at the end of its parent's group, not the list.
      const anchor = parentId ? this.#lastOptionInGroup(parentId) : null;
      if (anchor) anchor.insertAdjacentHTML("afterend", category.html);
      else this.createFormTarget.insertAdjacentHTML("beforebegin", category.html);

      const newOption = this.optionTargets.find(
        (option) => option.dataset.categoryId === String(category.id),
      );

      if (newOption) this.selectOption(newOption);
      if (!parentId) this.#addParentOption(category, newOption);

      this.searchTarget.value = "";
      this.filter();
      this.close();
      this.submitForm();
    } finally {
      this.creating = false;
      this.#setCreating(false);
    }
  }

  #parentPickerOpen() {
    return (
      this.hasParentPickerTarget &&
      !this.parentPickerTarget.classList.contains("hidden")
    );
  }

  // Disable every way of creating while a request runs, so a slow POST
  // visibly can't be repeated from the picker either.
  #setCreating(creating) {
    this.createFormTarget.disabled = creating;
    for (const row of this.parentOptionTargets) row.disabled = creating;
  }

  // The shown name is in the viewer's locale; a default category's stored
  // name can be in another one. Both find it, and either typed exactly means
  // the category exists, so creating it again is not offered.
  #optionNames(option) {
    const { categoryName, categoryStoredName } = option.dataset;
    return [categoryName, categoryStoredName, option.dataset.filterName].filter(Boolean);
  }

  #lastOptionInGroup(parentId) {
    let node = this.optionTargets.find(
      (option) => option.dataset.categoryId === String(parentId),
    );
    while (
      node?.nextElementSibling?.querySelector?.(
        "[data-testid=category-select-subcategory-indicator]",
      )
    ) {
      node = node.nextElementSibling;
    }
    return node;
  }

  // A top-level category created inline can be a parent straight away,
  // without reloading: add it to the parent picker in alphabetical order.
  #addParentOption(category, option) {
    if (!this.hasParentOptionTemplateTarget) return;

    const row =
      this.parentOptionTemplateTarget.content.firstElementChild.cloneNode(true);
    row.dataset.parentId = String(category.id);
    row.dataset.parentName = category.name;

    const badge = option?.querySelector("[data-category-select-badge]");
    const slot = row.querySelector("[data-category-select-parent-badge]");
    if (badge && slot) slot.replaceWith(badge.cloneNode(true));

    const name = category.name.toLocaleLowerCase();
    const before = this.parentOptionTargets.find(
      (existing) =>
        (existing.dataset.parentName || "").toLocaleLowerCase() > name,
    );
    this.parentRowsTarget.insertBefore(
      row,
      before || this.parentOptionTemplateTarget,
    );
  }

  async submitForm() {
    if (!this.autoSubmitValue) return;

    const form = this.element.closest("form");
    if (form) form.requestSubmit();
  }

  handleOutsideClick(event) {
    if (this.isOpen && !this.element.contains(event.target)) {
      this.close();
    }
  }

  clearCreateError() {
    this.createErrorTarget.textContent = "";
    this.createErrorTarget.classList.add("hidden");
  }

  showCreateError(message) {
    this.createErrorTarget.textContent =
      message || this.createErrorMessageValue;

    this.createErrorTarget.classList.remove("hidden");
  }
}
