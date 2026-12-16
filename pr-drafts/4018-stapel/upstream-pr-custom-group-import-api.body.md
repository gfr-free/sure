
## Problem

Reported while testing #4018 on a self-hosted instance:

1. **Export → import loses the groups.** `Family::DataExporter` writes `custom_group` with every account (via `as_json`), but `Family::DataImporter` never read it back. After export, reset and import, every account had lost its group.
2. **The v1 API doesn't return the field.** `GET /api/v1/accounts` and `GET /api/v1/accounts/:id` left `custom_group` out, and the `AccountDetail` schema didn't list it.

## What changes

- `Family::DataImporter#import_accounts` restores `custom_group`:
  - a string has NUL bytes removed, which PostgreSQL can't store, and is then squished and cut to `AccountGrouping::CUSTOM_GROUP_MAX_LENGTH` (the form's limit), so one bad name can't fail the whole import;
  - `null` clears the group, because the file says the account has none;
  - a missing key (an export from before the field) or a value that isn't text leaves the account's own group alone.
- The v1 account JSON returns `custom_group`. `AccountDetail` documents it as a nullable string, and `docs/api/openapi.yaml` is regenerated.

Writing the field through `PATCH /api/v1/accounts/:id` is left out on purpose; it stays read-only in the API for now.

## Stacking

This PR is based on `stack/account-subgroups`, which is the head of #4018, because the field only exists there. Please merge #4018 first; GitHub then retargets this PR to `main`.

## Validation

- New Minitest coverage: a full export round trip into another family, an older export without the key, `null` vs. a non-text value, an over-long name, a NUL byte, and the API field on show and index. The importer and API tests fail without the fix.
- `rake rswag:specs:swaggerize`: the openapi diff only adds `custom_group`.
- Rubocop, erb_lint and Brakeman are clean; CI is green.
