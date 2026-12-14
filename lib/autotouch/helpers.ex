defmodule Autotouch.Helpers do
  @moduledoc false

  alias Autotouch.Error

  @spec normalize_map(map()) :: {:ok, map()} | {:error, Error.t()}
  def normalize_map(map) when is_map(map) do
    normalized =
      map
      |> Enum.reject(fn {_k, v} -> is_nil(v) end)
      |> Map.new(fn {k, v} -> {to_string(k), v} end)

    {:ok, normalized}
  end

  def normalize_map(_other) do
    {:error, Error.validation("Expected a map payload.")}
  end

  @spec normalize_id(term(), String.t()) :: {:ok, String.t()} | {:error, Error.t()}
  def normalize_id(value, label) when is_binary(value) do
    case String.trim(value) do
      "" -> {:error, Error.validation("#{label} must be a non-empty string.")}
      cleaned -> {:ok, cleaned}
    end
  end

  def normalize_id(_value, label) do
    {:error, Error.validation("#{label} must be a non-empty string.")}
  end

  @spec normalize_ids(String.t() | [term()], String.t()) ::
          {:ok, [String.t()]} | {:error, Error.t()}
  def normalize_ids(value, label) when is_binary(value) do
    normalize_ids([value], label)
  end

  def normalize_ids(values, label) when is_list(values) do
    ids =
      values
      |> Enum.reduce([], fn
        item, acc when is_binary(item) ->
          case String.trim(item) do
            "" -> acc
            cleaned -> [cleaned | acc]
          end

        item, acc when is_integer(item) ->
          [Integer.to_string(item) | acc]

        _item, acc ->
          acc
      end)
      |> Enum.reverse()

    case ids do
      [] -> {:error, Error.validation("#{label} must contain at least one non-empty ID.")}
      list -> {:ok, list}
    end
  end

  def normalize_ids(_values, label) do
    {:error, Error.validation("#{label} must be an ID string or a list of IDs.")}
  end

  @spec encode_path_segment(String.t()) :: String.t()
  def encode_path_segment(segment) when is_binary(segment) do
    URI.encode(segment, &URI.char_unreserved?/1)
  end

  @spec stringify_employee_count(map()) :: map()
  def stringify_employee_count(payload) when is_map(payload) do
    case Map.fetch(payload, "employee_count") do
      {:ok, count} when is_integer(count) or is_float(count) ->
        Map.put(payload, "employee_count", to_string(count))

      _ ->
        payload
    end
  end
end
