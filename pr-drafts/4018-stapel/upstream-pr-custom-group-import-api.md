TITLE: Keep custom groups through export and import, and return them in the API
BASE: stack/account-subgroups (= head of #4018)   HEAD: gfr-free:fix/custom-group-import-api

## Problem

Reported while testing #4018 on a self-hosted instance:

1. **Export → import loses the groups.** `Family::DataExporter` writes `custom_group` with every account (via `as_json`), but `Family::DataImporter` never read it back. After export, reset and import, every account had lost its group.
2. **The v1 API doesn't return the field.** `GET /api/v1/accounts` and `GET /api/v1/accounts/:id` left `custom_group` out, and the `AccountDetail` schema didn't list it.

## What changes

- `Family::DataImporter#import_accounts` restores `custom_group`:
  - a string has NUL bytes removed, which PostgreSQL can't store, and is then squished and cut to `AccountGrouping::CUSTOM_GROUP_MAX_LENGTH` (the form's limit), so one bad name can't fail the whole import;
  - `null` clears the group, because the file says the account has none;
  - a missing key (an export from before the field) or a value that isn't text leaves the account's own group alone.
- The v1 account JSON returns `custom_group` as a read-only field. `AccountDetail` documents it as a nullable string, and `docs/api/openapi.yaml` is regenerated.

The API only reads the field: `PATCH /api/v1/accounts/:id` doesn't accept `custom_group`, so groups are still set in the app. Writing it through the API can follow in its own PR.

## Stacking

This PR is based on `stack/account-subgroups`, which is the head of #4018, because the field only exists there. Please merge #4018 first; I will then retarget this PR to `main`.

## Validation

- New Minitest coverage: a full export round trip into another family, an older export without the key, `null` vs. a non-text value, an over-long name, a NUL byte, and the API field on show and index. The importer and API tests fail without the fix.
- `rake rswag:specs:swaggerize`: the openapi diff only adds `custom_group`.
- Rubocop, erb_lint and Brakeman are clean; CI is green.
