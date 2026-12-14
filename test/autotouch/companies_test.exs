defmodule Autotouch.CompaniesTest do
  use ExUnit.Case, async: true

  alias Autotouch.Client
  alias Autotouch.Companies
  alias Autotouch.Error

  test "create/2 posts to /companies/ and converts numeric employee_count to string" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 201, headers: [], body: ~s({"id":"co_1","name":"Acme Corp"})}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"id" => "co_1"}} =
             Companies.create(client, %{
               name: "Acme Corp",
               domain: "acme.com",
               employee_count: 120,
               industry: nil
             })

    assert_receive {:request, req}
    assert req.method == :post
    assert req.url == "https://app.autotouch.ai/api/companies/"

    assert Jason.decode!(req.body) == %{
             "name" => "Acme Corp",
             "domain" => "acme.com",
             "employee_count" => "120"
           }
  end

  test "get/3 fetches GET /companies/{id} with optional query flags" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"id":"co_1","name":"Acme Corp"})}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"id" => "co_1"}} =
             Companies.get(client, "co_1", %{include_custom_fields: true})

    assert_receive {:request, req}
    assert req.method == :get
    assert req.url == "https://app.autotouch.ai/api/companies/co_1?include_custom_fields=true"
  end

  test "update/3 sends PATCH /companies/{id}, rejects domain, and stringifies employee_count" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"id":"co_1","industry":"B2B SaaS"})}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"industry" => "B2B SaaS"}} =
             Companies.update(client, "co_1", %{industry: "B2B SaaS", employee_count: 250})

    assert_receive {:request, req}
    assert req.method == :patch
    assert req.url == "https://app.autotouch.ai/api/companies/co_1"

    assert Jason.decode!(req.body) == %{
             "industry" => "B2B SaaS",
             "employee_count" => "250"
           }

    assert {:error, %Error{type: :validation}} =
             Companies.update(client, "co_1", %{domain: "new-acme.com"})
  end

  test "query/2 posts to /companies/query with default qualified_only and limit" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"companies":[{"id":"co_1"}]})}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"companies" => [%{"id" => "co_1"}]}} =
             Companies.query(client, %{search: "acme"})

    assert_receive {:request, req}
    assert req.method == :post
    assert req.url == "https://app.autotouch.ai/api/companies/query"

    assert Jason.decode!(req.body) == %{
             "search" => "acme",
             "qualified_only" => false,
             "limit" => 25
           }

    assert {:error, %Error{type: :validation}} = Companies.query(client, %{limit: 0})
  end

  test "delete/2 sends canonical selection payload to POST /companies/delete" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"deleted":1})}}
    end

    client = Client.new(api_key: "key", http_client: stub)
    assert {:ok, %{"deleted" => 1}} = Companies.delete(client, ["co_1"])

    assert_receive {:request, req}
    assert req.method == :post
    assert req.url == "https://app.autotouch.ai/api/companies/delete"

    assert Jason.decode!(req.body) == %{
             "selection" => %{
               "mode" => "ids",
               "ids" => ["co_1"]
             }
           }

    assert {:error, %Error{type: :validation}} = Companies.delete(client, [])
  end
end
