defmodule Autotouch.Leads do
  @moduledoc """
  Endpoints for creating, retrieving, updating, querying, upserting, and deleting leads.
  """

  alias Autotouch.Client
  alias Autotouch.Error
  alias Autotouch.Helpers

  @contact_channel_fields [
    "email",
    "emails",
    "email_addresses",
    "emailAddresses",
    "phone",
    "phones",
    "phone_number",
    "primary_phone",
    "phone_numbers",
    "phoneNumbers"
  ]

  @doc """
  Creates a new lead via `POST /leads/`.

  Both atom and string keys are accepted; `nil` values are omitted from the request body.
  """
  @spec create(Client.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def create(%Client{} = client, attrs) when is_map(attrs) do
    with {:ok, body} <- Helpers.normalize_map(attrs) do
      Client.request(client, :post, "/leads/", body: body)
    end
  end

  @doc """
  Fetches a single lead by ID via `GET /leads/{id}`.
  """
  @spec get(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def get(%Client{} = client, lead_id) do
    with {:ok, id} <- Helpers.normalize_id(lead_id, "lead_id") do
      Client.request(client, :get, "/leads/#{Helpers.encode_path_segment(id)}")
    end
  end

  @doc """
  Updates scalar profile fields on an existing lead via `PUT /leads/{id}`.

  Contact channels (emails and phone numbers) cannot be modified through `PUT /leads/{id}`.
  Use `add_contact_channels/3` (`POST /leads/{id}/contact-channels`) instead.
  """
  @spec update(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def update(%Client{} = client, lead_id, attrs) when is_map(attrs) do
    with {:ok, id} <- Helpers.normalize_id(lead_id, "lead_id"),
         {:ok, body} <- Helpers.normalize_map(attrs),
         :ok <- reject_contact_channel_fields(body) do
      Client.request(client, :put, "/leads/#{Helpers.encode_path_segment(id)}", body: body)
    end
  end

  @doc """
  Adds or merges email and phone contact channels onto a lead via
  `POST /leads/{id}/contact-channels`.

  Accepted keys include `:emails` (or `:email_addresses`) and `:phones`
  (or `:phone_numbers`).
  """
  @spec add_contact_channels(Client.t(), String.t(), map()) ::
          {:ok, map()} | {:error, Error.t()}
  def add_contact_channels(%Client{} = client, lead_id, channels) when is_map(channels) do
    with {:ok, id} <- Helpers.normalize_id(lead_id, "lead_id"),
         {:ok, body} <- Helpers.normalize_map(channels),
         :ok <- validate_contact_channels(body) do
      path = "/leads/#{Helpers.encode_path_segment(id)}/contact-channels"
      Client.request(client, :post, path, body: body)
    end
  end

  @doc """
  Searches, filters, and paginates leads via `POST /leads/query`.

  Supports top-level convenience keys `:limit` (default `25`) and `:cursor`, or an
  explicit `:pagination` map, alongside `:search`, `:filter`, `:sort`, `:include_count`,
  `:include_research_data`, and `:visible_columns`.

  Emails on returned leads appear in `email_addresses[].address`.
  """
  @spec query(Client.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def query(%Client{} = client, params \\ %{}) when is_map(params) do
    with {:ok, raw_body} <- Helpers.normalize_map(params),
         {:ok, body} <- build_query_payload(raw_body) do
      Client.request(client, :post, "/leads/query", body: body)
    end
  end

  @doc """
  Finds a lead by exact email match (case-insensitive across `email` and
  `email_addresses[].address`) and updates its scalar profile fields, or creates
  a new lead when no match exists.
  """
  @spec upsert_by_email(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def upsert_by_email(%Client{} = client, email, attrs \\ %{}) when is_map(attrs) do
    with {:ok, normalized_email} <- Helpers.normalize_id(email, "email"),
         {:ok, normalized_attrs} <- Helpers.normalize_map(attrs),
         {:ok, page} <- query(client, %{"search" => normalized_email, "limit" => 25}) do
      target_lower = String.downcase(normalized_email)
      leads = Map.get(page, "leads", [])

      case find_matching_lead(leads, target_lower) do
        {existing_id, existing_lead} ->
          scalar_updates =
            normalized_attrs
            |> Map.drop(@contact_channel_fields)
            |> Map.delete("custom_fields")

          if map_size(scalar_updates) > 0 do
            update(client, existing_id, scalar_updates)
          else
            {:ok, existing_lead}
          end

        nil ->
          create_payload = Map.put(normalized_attrs, "email", normalized_email)
          create(client, create_payload)
      end
    end
  end

  @doc """
  Deletes one or more leads by ID via `POST /leads/delete`.

  Sends the canonical selection payload `%{"selection" => %{"mode" => "ids", "ids" => ids}}`.
  """
  @spec delete(Client.t(), String.t() | [String.t()]) :: {:ok, map()} | {:error, Error.t()}
  def delete(%Client{} = client, lead_ids) do
    with {:ok, ids} <- Helpers.normalize_ids(lead_ids, "lead_ids") do
      payload = %{
        "selection" => %{
          "mode" => "ids",
          "ids" => ids
        }
      }

      Client.request(client, :post, "/leads/delete", body: payload)
    end
  end

  defp reject_contact_channel_fields(body) do
    case Enum.find(@contact_channel_fields, &Map.has_key?(body, &1)) do
      nil ->
        :ok

      field ->
        {:error,
         Error.validation(
           "Field \"#{field}\" cannot be updated via PUT /leads/{id}. " <>
             "Use Autotouch.Leads.add_contact_channels/3 instead."
         )}
    end
  end

  defp validate_contact_channels(body) do
    has_emails_short = Map.has_key?(body, "emails")

    has_emails_long =
      Map.has_key?(body, "email_addresses") or Map.has_key?(body, "emailAddresses")

    has_phones_short = Map.has_key?(body, "phones")

    has_phones_long =
      Map.has_key?(body, "phone_numbers") or Map.has_key?(body, "phoneNumbers")

    has_emails = has_emails_short or has_emails_long
    has_phones = has_phones_short or has_phones_long

    cond do
      not has_emails and not has_phones ->
        {:error,
         Error.validation(
           "Provide at least one of emails, email_addresses, phones, or phone_numbers."
         )}

      has_emails_short and has_emails_long ->
        {:error, Error.validation("Provide emails or email_addresses, not both.")}

      has_phones_short and has_phones_long ->
        {:error, Error.validation("Provide phones or phone_numbers, not both.")}

      true ->
        :ok
    end
  end

  defp build_query_payload(body) do
    {raw_pagination, rest} = Map.pop(body, "pagination")

    pagination =
      case raw_pagination do
        map when is_map(map) ->
          {:ok, normalized} = Helpers.normalize_map(map)
          normalized

        _ ->
          %{}
      end

    {limit, rest} = Map.pop(rest, "limit")
    {cursor, rest} = Map.pop(rest, "cursor")

    pagination =
      pagination
      |> maybe_put("limit", limit)
      |> maybe_put("cursor", cursor)
      |> Map.put_new("limit", 25)

    case Map.get(pagination, "limit") do
      value when is_integer(value) and value >= 1 ->
        {:ok, Map.put(rest, "pagination", pagination)}

      _ ->
        {:error, Error.validation("limit must be an integer greater than or equal to 1.")}
    end
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp find_matching_lead(leads, target_lower) when is_list(leads) do
    Enum.find_value(leads, fn
      lead when is_map(lead) ->
        if lead_matches_email?(lead, target_lower) do
          extract_lead_id(lead)
        end

      _ ->
        nil
    end)
  end

  defp find_matching_lead(_leads, _target_lower), do: nil

  defp extract_lead_id(lead) do
    raw_id = Map.get(lead, "id") || Map.get(lead, "_id")

    if is_binary(raw_id) and String.trim(raw_id) != "" do
      {String.trim(raw_id), lead}
    else
      nil
    end
  end

  defp lead_matches_email?(lead, target_lower) do
    direct_match? =
      case Map.get(lead, "email") do
        email when is_binary(email) -> email |> String.trim() |> String.downcase() == target_lower
        _ -> false
      end

    direct_match? or email_addresses_match?(Map.get(lead, "email_addresses"), target_lower)
  end

  defp email_addresses_match?(entries, target_lower) when is_list(entries) do
    Enum.any?(entries, fn
      entry when is_binary(entry) ->
        entry |> String.trim() |> String.downcase() == target_lower

      entry when is_map(entry) ->
        Enum.any?(["address", "email", "value"], fn key ->
          case Map.get(entry, key) do
            val when is_binary(val) -> val |> String.trim() |> String.downcase() == target_lower
            _ -> false
          end
        end)

      _ ->
        false
    end)
  end

  defp email_addresses_match?(_entries, _target_lower), do: false
end
