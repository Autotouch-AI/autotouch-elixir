# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-14

### Added

- `Autotouch.Client` using Erlang's built-in `:httpc` and `:ssl` with a configurable `http_client` callback for deterministic testing and custom HTTP stacks.
- `Autotouch.Error` structured exception for configuration, validation, authentication, not-found, rate-limit, API, network, and JSON decoding errors.
- `Autotouch.Auth.check/1` for verifying Developer API Key credentials and inspecting granted scopes (`GET /auth/check`).
- `Autotouch.Leads` resource module covering `create/2`, `get/2`, `update/3`, `add_contact_channels/3`, `query/2`, `upsert_by_email/3`, and `delete/2`.
- `Autotouch.Companies` resource module covering `create/2`, `get/3`, `update/3`, `query/2`, and `delete/2`, including automatic string coercion for numeric `employee_count` values.
