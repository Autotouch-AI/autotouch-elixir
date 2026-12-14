defmodule Autotouch.Companies do
  @moduledoc """
  Endpoints for creating, retrieving, updating, querying, and deleting companies.
  """

  alias Autotouch.Client
  alias Autotouch.Error
  alias Autotouch.Helpers

  @doc """
  Creates a new company via `POST /companies/`.

  Numeric `:employee_count` values are automatically converted to strings as
  required by the Autotouch API.
  """
  @spec create(Client.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def create(%Client{} = client, attrs) when is_map(attrs) do
    with {:ok, normalized} <- Helpers.normalize_map(attrs) do
      body = Helpers.stringify_employee_count(normalized)
      Client.request(client, :post, "/companies/", body: body)
    end
  end

  @doc """
  Fetches a single company by ID via `GET /companies/{id}`.

  Optional `query` parameters such as `:include_custom_fields`, `:include_provenance`,
  and `:include_relationships` can be passed as a map or keyword list.
  """
  @spec get(Client.t(), String.t(), map() | keyword()) :: {:ok, map()} | {:error, Error.t()}
  def get(%Client{} = client, company_id, query \\ %{})
      when is_map(query) or is_list(query) do
    with {:ok, id} <- Helpers.normalize_id(company_id, "company_id") do
      path = "/companies/#{Helpers.encode_path_segment(id)}"
      Client.request(client, :get, path, query: query)
    end
  end

  @doc """
  Updates mutable fields on an existing company via `PATCH /companies/{id}`.

  Note: `domain` cannot be modified via `PATCH /companies/{id}` and is rejected
  with a validation error. Numeric `employee_count` values are automatically
  converted to strings.
  """
  @spec update(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def update(%Client{} = client, company_id, attrs) when is_map(attrs) do
    with {:ok, id} <- Helpers.normalize_id(company_id, "company_id"),
         {:ok, normalized} <- Helpers.normalize_map(attrs),
         :ok <- reject_domain_field(normalized) do
      body = Helpers.stringify_employee_count(normalized)
      path = "/companies/#{Helpers.encode_path_segment(id)}"
      Client.request(client, :patch, path, body: body)
    end
  end

  @doc """
  Searches, filters, and paginates companies via `POST /companies/query`.

  Defaults `qualified_only` to `false` and `limit` to `25` when omitted.
  """
  @spec query(Client.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def query(%Client{} = client, params \\ %{}) when is_map(params) do
    with {:ok, raw_body} <- Helpers.normalize_map(params),
         {:ok, body} <- build_query_payload(raw_body) do
      Client.request(client, :post, "/companies/query", body: body)
    end
  end

  @doc """
  Deletes one or more companies from the workspace via `POST /companies/delete`.

  Sends the canonical selection payload `%{"selection" => %{"mode" => "ids", "ids" => ids}}`.
  """
  @spec delete(Client.t(), String.t() | [String.t()]) :: {:ok, map()} | {:error, Error.t()}
  def delete(%Client{} = client, company_ids) do
    with {:ok, ids} <- Helpers.normalize_ids(company_ids, "company_ids") do
      payload = %{
        "selection" => %{
          "mode" => "ids",
          "ids" => ids
        }
      }

      Client.request(client, :post, "/companies/delete", body: payload)
    end
  end

  defp reject_domain_field(body) do
    if Map.has_key?(body, "domain") do
      {:error, Error.validation("Field \"domain\" cannot be updated via PATCH /companies/{id}.")}
    else
      :ok
    end
  end

  defp build_query_payload(body) do
    qualified_only =
      case Map.fetch(body, "qualified_only") do
        {:ok, value} -> !!value
        :error -> false
      end

    body =
      body
      |> Map.put("qualified_only", qualified_only)
      |> Map.put_new("limit", 25)

    case Map.get(body, "limit") do
      value when is_integer(value) and value >= 1 ->
        {:ok, body}

      _ ->
        {:error, Error.validation("limit must be an integer greater than or equal to 1.")}
    end
  end
end
