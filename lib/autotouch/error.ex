defmodule Autotouch.Error do
  @moduledoc """
  Structured error returned or raised by the Autotouch SDK.

  Every API function returns `{:error, %Autotouch.Error{}}` on failure.
  Configuration errors raised by `Autotouch.Client.new/1` also use this
  exception struct.
  """

  @type http_error_type :: :authentication | :not_found | :rate_limit | :validation | :api
  @type error_type :: :config | :network | :decode | http_error_type()

  @type t :: %__MODULE__{
          type: error_type(),
          message: String.t(),
          status: non_neg_integer() | nil,
          body: term(),
          retry_after: String.t() | nil,
          reason: term()
        }

  defexception [:type, :message, :status, :body, :retry_after, :reason]

  @doc """
  Builds a `:config` error.
  """
  @spec config(String.t()) :: t()
  def config(message) when is_binary(message) do
    %__MODULE__{type: :config, message: message}
  end

  @doc """
  Builds a `:validation` error.
  """
  @spec validation(String.t()) :: t()
  def validation(message) when is_binary(message) do
    %__MODULE__{type: :validation, message: message}
  end

  @doc """
  Builds a `:network` error from a transport failure reason.
  """
  @spec network(term()) :: t()
  def network(reason) do
    %__MODULE__{
      type: :network,
      message: "HTTP transport error: #{inspect(reason)}",
      reason: reason
    }
  end

  @doc """
  Builds a `:decode` error when a JSON response body cannot be parsed.
  """
  @spec decode(term(), binary()) :: t()
  def decode(reason, body) do
    %__MODULE__{
      type: :decode,
      message: "Failed to decode JSON response: #{inspect(reason)}",
      body: body,
      reason: reason
    }
  end

  @doc """
  Builds an error struct from a non-2xx HTTP response.
  """
  @spec from_response(non_neg_integer(), term(), [{String.t(), String.t()}]) :: t()
  def from_response(status, body, headers \\ []) when is_integer(status) do
    type = classify_status(status)
    message = extract_message(body, status)
    retry_after = find_header(headers, "retry-after")

    %__MODULE__{
      type: type,
      message: message,
      status: status,
      body: body,
      retry_after: retry_after
    }
  end

  defp classify_status(status) when status in [401, 403], do: :authentication
  defp classify_status(404), do: :not_found
  defp classify_status(429), do: :rate_limit
  defp classify_status(status) when status in [400, 422], do: :validation
  defp classify_status(_status), do: :api

  defp extract_message(%{"detail" => detail}, _status) when is_binary(detail) and detail != "" do
    detail
  end

  defp extract_message(%{"detail" => detail}, _status) when is_list(detail) do
    detail
    |> Enum.map(&format_detail_item/1)
    |> Enum.reject(&(&1 == ""))
    |> case do
      [] -> "Validation error"
      parts -> Enum.join(parts, "; ")
    end
  end

  defp extract_message(%{"message" => msg}, _status) when is_binary(msg) and msg != "", do: msg
  defp extract_message(%{"error" => err}, _status) when is_binary(err) and err != "", do: err

  defp extract_message(%{"error" => %{"message" => msg}}, _status)
       when is_binary(msg) and msg != "" do
    msg
  end

  defp extract_message(body, _status) when is_binary(body) do
    case String.trim(body) do
      "" -> "Autotouch API request failed"
      trimmed -> trimmed
    end
  end

  defp extract_message(_body, status), do: "Autotouch API returned HTTP #{status}"

  defp format_detail_item(%{"msg" => msg, "loc" => loc}) when is_list(loc) do
    "#{Enum.join(loc, ".")}: #{msg}"
  end

  defp format_detail_item(%{"msg" => msg}) when is_binary(msg), do: msg
  defp format_detail_item(other) when is_binary(other), do: other
  defp format_detail_item(other), do: inspect(other)

  defp find_header(headers, target) when is_list(headers) do
    Enum.find_value(headers, fn
      {key, value} when is_binary(key) and is_binary(value) ->
        if String.downcase(key) == target, do: value

      _ ->
        nil
    end)
  end

  defp find_header(_headers, _target), do: nil
end
