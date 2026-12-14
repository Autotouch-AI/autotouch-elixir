defmodule Autotouch.AuthTest do
  use ExUnit.Case, async: true

  alias Autotouch.Auth
  alias Autotouch.Client

  test "check/1 sends GET /auth/check with bearer authorization" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})

      body =
        Jason.encode!(%{
          "authenticated" => true,
          "email" => "rep@acme.com",
          "organization_id" => "org_123",
          "granted_scopes" => ["leads:read", "leads:write"]
        })

      {:ok, %{status: 200, headers: [{"content-type", "application/json"}], body: body}}
    end

    client = Client.new(api_key: "at_live_key", http_client: stub)

    assert {:ok,
            %{
              "authenticated" => true,
              "email" => "rep@acme.com",
              "organization_id" => "org_123",
              "granted_scopes" => ["leads:read", "leads:write"]
            }} = Auth.check(client)

    assert_receive {:request, req}
    assert req.method == :get
    assert req.url == "https://app.autotouch.ai/api/auth/check"
    assert req.body == nil
    assert {"authorization", "Bearer at_live_key"} in req.headers
    assert {"accept", "application/json"} in req.headers
  end
end
