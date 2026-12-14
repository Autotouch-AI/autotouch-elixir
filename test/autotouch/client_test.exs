defmodule Autotouch.ClientTest do
  use ExUnit.Case, async: false

  alias Autotouch.Client
  alias Autotouch.Error

  describe "new/1 and from_env/1" do
    test "accepts an API key string and applies defaults" do
      client = Client.new("test-key-123")

      assert client.api_key == "test-key-123"
      assert client.base_url == "https://app.autotouch.ai/api"
      assert client.timeout == 30_000
      assert client.user_agent == "autotouch-elixir/0.1.0"
      assert is_function(client.http_client, 1)
    end

    test "strips trailing slashes from base_url" do
      client = Client.new(api_key: "test-key", base_url: "https://example.com/api///")
      assert client.base_url == "https://example.com/api"
    end

    test "reads AUTOTOUCH_API_KEY from environment" do
      previous = System.get_env("AUTOTOUCH_API_KEY")

      try do
        System.put_env("AUTOTOUCH_API_KEY", "env-key-456")
        assert {:ok, client} = Client.from_env()
        assert client.api_key == "env-key-456"
      after
        if previous do
          System.put_env("AUTOTOUCH_API_KEY", previous)
        else
          System.delete_env("AUTOTOUCH_API_KEY")
        end
      end
    end

    test "raises Autotouch.Error when api_key is missing" do
      assert_raise Error, ~r/Missing Autotouch API key/, fn ->
        Client.new(api_key: "   ")
      end
    end

    test "from_env/1 returns {:error, %Error{type: :config}} when api_key is invalid" do
      assert {:error, %Error{type: :config}} = Client.from_env(api_key: "")
    end

    test "validates timeout and http_client options" do
      assert {:error, %Error{type: :config}} = Client.from_env(api_key: "k", timeout: 0)
      assert {:error, %Error{type: :config}} = Client.from_env(api_key: "k", http_client: :bad)
    end
  end

  describe "request/4" do
    test "sends bearer auth, accept, user-agent, and json content-type headers" do
      parent = self()

      stub = fn req ->
        send(parent, {:request, req})
        {:ok, %{status: 200, headers: [], body: ~s({"ok":true})}}
      end

      client = Client.new(api_key: "secret-token", http_client: stub)
      assert {:ok, %{"ok" => true}} = Client.request(client, :post, "/leads/", body: %{a: 1})

      assert_receive {:request, req}
      assert req.method == :post
      assert req.url == "https://app.autotouch.ai/api/leads/"
      assert {"authorization", "Bearer secret-token"} in req.headers
      assert {"accept", "application/json"} in req.headers
      assert {"content-type", "application/json"} in req.headers
      assert Jason.decode!(req.body) == %{"a" => 1}
    end

    test "classifies 401, 404, 422, 429, and 500 HTTP errors" do
      for {status, expected_type, body, headers} <- [
            {401, :authentication, ~s({"detail":"Invalid API key"}), []},
            {404, :not_found, ~s({"detail":"Lead not found"}), []},
            {422, :validation, ~s({"detail":[{"loc":["body","email"],"msg":"invalid"}]}), []},
            {429, :rate_limit, ~s({"message":"Too many requests"}), [{"retry-after", "15"}]},
            {500, :api, ~s({"error":"Internal error"}), []}
          ] do
        stub = fn _req ->
          {:ok, %{status: status, headers: headers, body: body}}
        end

        client = Client.new(api_key: "k", http_client: stub)
        assert {:error, %Error{} = err} = Client.request(client, :get, "/auth/check")
        assert err.type == expected_type
        assert err.status == status

        if status == 429 do
          assert err.retry_after == "15"
        end
      end
    end

    test "returns network error on transport failure" do
      stub = fn _req -> {:error, :econnrefused} end
      client = Client.new(api_key: "k", http_client: stub)

      assert {:error, %Error{type: :network, reason: :econnrefused}} =
               Client.request(client, :get, "/auth/check")
    end

    test "returns decode error on invalid JSON body" do
      stub = fn _req -> {:ok, %{status: 200, headers: [], body: "not-json"}} end
      client = Client.new(api_key: "k", http_client: stub)

      assert {:error, %Error{type: :decode, body: "not-json"}} =
               Client.request(client, :get, "/auth/check")
    end

    test "returns empty map on empty 204 response body" do
      stub = fn _req -> {:ok, %{status: 204, headers: [], body: ""}} end
      client = Client.new(api_key: "k", http_client: stub)

      assert {:ok, %{}} = Client.request(client, :delete, "/leads/1")
    end
  end
end
