import { Controller } from "@hotwired/stimulus";

// Connects to data-controller="rule--conditions"
export default class extends Controller {
  static values = { conditionFilters: Array, valuelessOperators: Array };
  static targets = [
    "destroyField",
    "filterValue",
    "operatorSelect",
    "subConditionTemplate",
    "subConditionsList",
    "plainValueTemplate",
    "pickerTemplate",
  ];

  connect() {
    // Hide value field on initial load for valueless operators (e.g. "is_null")
    this.#toggleValueFieldVisibility();
  }

  addSubCondition() {
    const html = this.subConditionTemplateTarget.innerHTML.replaceAll(
      "IDX_CHILD_PLACEHOLDER",
      this.#uniqueKey(),
    );

    this.subConditionsListTarget.insertAdjacentHTML("beforeend", html);
  }

  remove(e) {
    e.preventDefault();
    e.stopPropagation();
    
    // Find the parent rules controller before removing the condition
    const rulesEl = this.element.closest('[data-controller~="rules"]');

    if (e.params.destroy) {
      this.destroyFieldTarget.value = true;
      this.element.classList.add("hidden");
    } else {
      this.element.remove();
    }

    // Update the prefixes of all conditions from the parent rules controller
    if (rulesEl) {
      const rulesController = this.application.getControllerForElementAndIdentifier(rulesEl, "rules");
      if (rulesController && typeof rulesController.updateConditionPrefixes === "function") {
        rulesController.updateConditionPrefixes();
      }
    }
  }

  handleConditionTypeChange(e) {
    const conditionFilter = this.conditionFiltersValue.find(
      (filter) => filter.key === e.target.value,
    );

    if (conditionFilter.picker) {
      this.#buildPickerFor(conditionFilter.picker);
    } else if (conditionFilter.type === "select") {
      this.#restorePlainValueField();
      this.#buildSelectFor(conditionFilter);
    } else {
      this.#restorePlainValueField();
      this.#buildTextInputFor(conditionFilter);
    }

    this.#updateOperatorsField(conditionFilter);
    this.#toggleValueFieldVisibility();
  }

  handleOperatorChange(e) {
    this.#toggleValueFieldVisibility();
  }

  // The field that posts the value: a plain input or select, or the hidden
  // input of a picker (whose search box must not count).
  get valueInputEl() {
    return this.filterValueTarget.querySelector('[name$="[value]"]');
  }

  // Category and merchant use the transaction form's searchable pickers,
  // rendered blank by the server; the picker's controller connects once the
  // clone is in the document.
  #buildPickerFor(picker) {
    const pickerTemplate = this.pickerTemplateTargets.find(
      (template) => template.dataset.picker === picker,
    );
    if (!pickerTemplate) return;

    this.filterValueTarget.replaceChildren(pickerTemplate.content.cloneNode(true));
  }

  // A picker replaced the plain field; put a plain one back for the select
  // and text builders to convert.
  #restorePlainValueField() {
    if (!this.filterValueTarget.querySelector("[data-rule-value-picker]")) return;

    this.filterValueTarget.replaceChildren(
      this.plainValueTemplateTarget.content.cloneNode(true),
    );
  }

  #updateOperatorsField(conditionFilter) {
    this.operatorSelectTarget.innerHTML = "";

    for (const operator of conditionFilter.operators) {
      const optionEl = document.createElement("option");
      optionEl.value = operator[1];
      optionEl.textContent = operator[0];
      this.operatorSelectTarget.appendChild(optionEl);
    }
  }

  #buildSelectFor(conditionFilter) {
    const selectEl = this.#convertFormFieldTo("select", this.valueInputEl);

    for (const option of conditionFilter.options) {
      const optionEl = document.createElement("option");
      optionEl.value = option[1];
      optionEl.textContent = option[0];
      selectEl.appendChild(optionEl);
    }

    this.valueInputEl.replaceWith(selectEl);
  }

  #buildTextInputFor(conditionFilter) {
    const textInput = this.#convertFormFieldTo("input", this.valueInputEl);
    textInput.placeholder = "Enter a value";
    textInput.type = conditionFilter.type; // "text" || "number"
    if (conditionFilter.type === "number") {
      textInput.step = conditionFilter.number_step;
    }

    this.valueInputEl.replaceWith(textInput);
  }

  #convertFormFieldTo(type, el) {
    const priorClasses = el.classList;
    const priorId = el.id;
    const priorName = el.name;

    const newFormField = document.createElement(type);
    newFormField.classList.add(...priorClasses);
    newFormField.id = priorId;
    newFormField.name = priorName;

    return newFormField;
  }

  #uniqueKey() {
    this.keySequence = (this.keySequence ?? 0) + 1;
    return Date.now() * 1000 + this.keySequence;
  }

  #toggleValueFieldVisibility() {
    const operator = this.operatorSelectTarget.value;

    if (this.valuelessOperatorsValue.includes(operator)) {
      this.filterValueTarget.classList.add("hidden");
      // Clear the value since it's not needed
      if (this.valueInputEl) {
        this.valueInputEl.value = "";
      }
    } else {
      this.filterValueTarget.classList.remove("hidden");
    }
  }
}
