# Autotouch Elixir SDK

Official Elixir SDK for [Autotouch AI](https://www.autotouch.ai).

Autotouch is the outbound harness for B2B sales teams: find accounts and prospects showing intent, run account research, enrich verified work emails and mobile numbers, and coordinate multichannel outreach across email, phone calls, and LinkedIn with rep approval on every message.

- **Minimal dependencies** — built on Erlang's built-in `:httpc` and `:ssl` plus `Jason`, with a pluggable `http_client` callback for deterministic tests or custom transports.
- **Full CRUD and query coverage** — authentication checks, leads, lead contact channels, email upserts, and companies.
- **Structured error handling** — returns `{:ok, data}` or `{:error, %Autotouch.Error{}}` with typed error categories and HTTP status metadata.

## Installation

Add `autotouch` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:autotouch, "~> 0.1.0"}
  ]
end
```

Then fetch dependencies:

```bash
mix deps.get
```

## Authentication

Generate a scoped Developer API Key in the [Autotouch web app](https://app.autotouch.ai) (**Settings -> Developer API Keys**). See the [REST API Quickstart](https://www.autotouch.ai/docs/api/quickstart) for required scopes such as `leads:read`, `leads:write`, `companies:read`, and `companies:write`.

Set `AUTOTOUCH_API_KEY` in your environment, or pass the key directly to `Autotouch.Client.new/1`:

```bash
export AUTOTOUCH_API_KEY="your-api-key"
```

```elixir
client = Autotouch.Client.new()
{:ok, auth} = Autotouch.Auth.check(client)
IO.inspect(auth["email"])
```

You can also pass options explicitly:

```elixir
client =
  Autotouch.Client.new(
    api_key: "your-api-key",
    base_url: "https://app.autotouch.ai/api",
    timeout: 30_000
  )

{:ok, auth} = Autotouch.Auth.check(client)
```

For non-raising construction from environment variables, use `Autotouch.Client.from_env/1`:

```elixir
{:ok, client} = Autotouch.Client.from_env()
```

## Quickstart

### Leads

```elixir
client = Autotouch.Client.new()

# Create a lead
{:ok, lead} =
  Autotouch.Leads.create(client, %{
    email: "alex@acme.com",
    first_name: "Alex",
    last_name: "Rivera",
    title: "VP of Sales",
    company_name: "Acme Corp",
    company_domain: "acme.com",
    lead_status: "qualified"
  })

lead_id = lead["id"]

# Fetch a lead by ID
{:ok, fetched} = Autotouch.Leads.get(client, lead_id)

# Update scalar profile fields on a lead
{:ok, updated} =
  Autotouch.Leads.update(client, lead_id, %{
    title: "SVP of Sales",
    lead_status: "qualified"
  })

# Add or merge contact channels (emails and phones)
{:ok, _channels} =
  Autotouch.Leads.add_contact_channels(client, lead_id, %{
    emails: ["alex.rivera@acme.com"],
    phones: ["+1-555-0100"]
  })

# Query leads (emails are returned in email_addresses[].address)
{:ok, page} =
  Autotouch.Leads.query(client, %{
    search: "acme.com",
    limit: 25
  })

for item <- Map.get(page, "leads", []) do
  primary_email =
    case item["email_addresses"] do
      [%{"address" => address} | _] -> address
      _ -> item["email"]
    end

  IO.puts("#{item["id"]} #{primary_email}")
end

# Upsert a lead by exact email match
{:ok, _upserted} =
  Autotouch.Leads.upsert_by_email(client, "alex@acme.com", %{
    title: "CRO",
    company_name: "Acme Corp"
  })

# Delete one or more leads
{:ok, _deleted} = Autotouch.Leads.delete(client, [lead_id])
```

### Companies

```elixir
client = Autotouch.Client.new()

# Create a company (numeric employee_count is automatically converted to a string)
{:ok, company} =
  Autotouch.Companies.create(client, %{
    name: "Acme Corp",
    domain: "acme.com",
    industry: "Software",
    employee_count: 120,
    city: "New York",
    country: "United States"
  })

company_id = company["id"]

# Fetch a company by ID
{:ok, fetched} = Autotouch.Companies.get(client, company_id)

# Update a company (PATCH does not modify domain)
{:ok, updated} =
  Autotouch.Companies.update(client, company_id, %{
    industry: "B2B SaaS",
    employee_count: "150"
  })

# Query companies
{:ok, page} =
  Autotouch.Companies.query(client, %{
    search: "acme.com",
    qualified_only: false,
    limit: 25
  })

# Delete one or more companies
{:ok, _deleted} = Autotouch.Companies.delete(client, [company_id])
```

### Error Handling

All API functions return `{:ok, result}` or `{:error, %Autotouch.Error{}}`:

```elixir
case Autotouch.Auth.check(client) do
  {:ok, auth} ->
    IO.puts("Authenticated as #{auth["email"]}")

  {:error, %Autotouch.Error{type: :authentication, status: status, message: msg}} ->
    IO.puts("Authentication failed (#{status}): #{msg}")

  {:error, %Autotouch.Error{type: :rate_limit, retry_after: retry_after, message: msg}} ->
    IO.puts("Rate limited (retry after #{retry_after || "?"}s): #{msg}")

  {:error, %Autotouch.Error{type: :validation, message: msg}} ->
    IO.puts("Validation error: #{msg}")

  {:error, %Autotouch.Error{} = error} ->
    IO.puts("Error (#{error.type}): #{error.message}")
end
```

### Custom HTTP Client

Pass an `:http_client` function to `Autotouch.Client.new/1` to wrap requests with your own HTTP stack (`Req`, `Finch`, `Tesla`) or deterministic test stubs:

```elixir
stub = fn %{method: :get, url: _url, headers: _headers} ->
  {:ok, %{status: 200, headers: [{"content-type", "application/json"}], body: ~s({"ok":true})}}
end

client = Autotouch.Client.new(api_key: "test-key", http_client: stub)
```

## API Reference

| Function | HTTP Endpoint | Description |
| --- | --- | --- |
| `Autotouch.Auth.check/1` | `GET /auth/check` | Verify credentials and inspect granted scopes |
| `Autotouch.Leads.create/2` | `POST /leads/` | Create a lead |
| `Autotouch.Leads.get/2` | `GET /leads/{id}` | Retrieve a lead by ID |
| `Autotouch.Leads.update/3` | `PUT /leads/{id}` | Update scalar profile fields on a lead |
| `Autotouch.Leads.add_contact_channels/3` | `POST /leads/{id}/contact-channels` | Add or merge email and phone channels on a lead |
| `Autotouch.Leads.query/2` | `POST /leads/query` | Search, filter, and paginate leads |
| `Autotouch.Leads.upsert_by_email/3` | `POST /leads/query` + `PUT`/`POST` | Update matching lead by email or create a new lead |
| `Autotouch.Leads.delete/2` | `POST /leads/delete` | Delete one or more leads by ID |
| `Autotouch.Companies.create/2` | `POST /companies/` | Create a company |
| `Autotouch.Companies.get/3` | `GET /companies/{id}` | Retrieve a company by ID |
| `Autotouch.Companies.update/3` | `PATCH /companies/{id}` | Update mutable company fields (excludes `domain`) |
| `Autotouch.Companies.query/2` | `POST /companies/query` | Search, filter, and paginate companies |
| `Autotouch.Companies.delete/2` | `POST /companies/delete` | Delete one or more companies by ID |

## Related Resources

- [Autotouch AI](https://www.autotouch.ai)
- [Autotouch App](https://app.autotouch.ai)
- [REST API Quickstart](https://www.autotouch.ai/docs/api/quickstart)
- [Integrations](https://www.autotouch.ai/integrations)
- [Autotouch CLI (`pipx install autotouch-cli`)](https://www.autotouch.ai/docs/api/cli)
- [Connect ChatGPT, Claude & MCP Clients](https://www.autotouch.ai/docs/api/connect-chatgpt-claude)

## License

MIT — see [LICENSE](https://github.com/Autotouch-AI/autotouch-elixir/blob/main/LICENSE).
