defmodule Autotouch.LeadsTest do
  use ExUnit.Case, async: true

  alias Autotouch.Client
  alias Autotouch.Error
  alias Autotouch.Leads

  test "create/2 posts to /leads/ and strips nil values" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 201, headers: [], body: ~s({"id":"lead_1","email":"alex@acme.com"})}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"id" => "lead_1"}} =
             Leads.create(client, %{
               email: "alex@acme.com",
               first_name: "Alex",
               title: nil
             })

    assert_receive {:request, req}
    assert req.method == :post
    assert req.url == "https://app.autotouch.ai/api/leads/"
    assert Jason.decode!(req.body) == %{"email" => "alex@acme.com", "first_name" => "Alex"}
  end

  test "get/2 fetches GET /leads/{id} and rejects blank IDs" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"id":"lead/1"})}}
    end

    client = Client.new(api_key: "key", http_client: stub)
    assert {:ok, %{"id" => "lead/1"}} = Leads.get(client, "lead/1")

    assert_receive {:request, req}
    assert req.method == :get
    assert req.url == "https://app.autotouch.ai/api/leads/lead%2F1"

    assert {:error, %Error{type: :validation}} = Leads.get(client, "   ")
  end

  test "update/3 sends PUT /leads/{id} for scalar fields and rejects contact channels" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"id":"lead_1","title":"SVP of Sales"})}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"title" => "SVP of Sales"}} =
             Leads.update(client, "lead_1", %{title: "SVP of Sales"})

    assert_receive {:request, req}
    assert req.method == :put
    assert req.url == "https://app.autotouch.ai/api/leads/lead_1"
    assert Jason.decode!(req.body) == %{"title" => "SVP of Sales"}

    assert {:error, %Error{type: :validation}} =
             Leads.update(client, "lead_1", %{email: "new@acme.com"})

    assert {:error, %Error{type: :validation}} =
             Leads.update(client, "lead_1", %{phones: ["+1-555-0100"]})
  end

  test "add_contact_channels/3 posts to /leads/{id}/contact-channels and validates keys" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"id":"lead_1"})}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"id" => "lead_1"}} =
             Leads.add_contact_channels(client, "lead_1", %{
               emails: ["alex.rivera@acme.com"],
               phones: ["+1-555-0100"]
             })

    assert_receive {:request, req}
    assert req.method == :post
    assert req.url == "https://app.autotouch.ai/api/leads/lead_1/contact-channels"

    assert Jason.decode!(req.body) == %{
             "emails" => ["alex.rivera@acme.com"],
             "phones" => ["+1-555-0100"]
           }

    assert {:error, %Error{type: :validation}} =
             Leads.add_contact_channels(client, "lead_1", %{})

    assert {:error, %Error{type: :validation}} =
             Leads.add_contact_channels(client, "lead_1", %{
               emails: ["a@b.com"],
               email_addresses: ["a@b.com"]
             })
  end

  test "query/2 builds pagination payload and returns email_addresses[].address" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})

      body =
        Jason.encode!(%{
          "leads" => [
            %{
              "id" => "lead_1",
              "email_addresses" => [%{"address" => "alex@acme.com"}]
            }
          ]
        })

      {:ok, %{status: 200, headers: [], body: body}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"leads" => [%{"email_addresses" => [%{"address" => "alex@acme.com"}]}]}} =
             Leads.query(client, %{search: "acme.com", limit: 10, cursor: "next_1"})

    assert_receive {:request, req}
    assert req.method == :post
    assert req.url == "https://app.autotouch.ai/api/leads/query"

    assert Jason.decode!(req.body) == %{
             "search" => "acme.com",
             "pagination" => %{"limit" => 10, "cursor" => "next_1"}
           }

    assert {:error, %Error{type: :validation}} = Leads.query(client, %{limit: 0})
  end

  test "upsert_by_email/3 updates matching lead found in email_addresses[].address" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})

      case {req.method, req.url} do
        {:post, "https://app.autotouch.ai/api/leads/query"} ->
          body =
            Jason.encode!(%{
              "leads" => [
                %{
                  "id" => "lead_existing",
                  "email_addresses" => [%{"address" => "Alex@Acme.com"}]
                }
              ]
            })

          {:ok, %{status: 200, headers: [], body: body}}

        {:put, "https://app.autotouch.ai/api/leads/lead_existing"} ->
          {:ok, %{status: 200, headers: [], body: ~s({"id":"lead_existing","title":"CRO"})}}
      end
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"id" => "lead_existing", "title" => "CRO"}} =
             Leads.upsert_by_email(client, "alex@acme.com", %{
               title: "CRO",
               email: "ignored@acme.com",
               phones: ["+1-555-0100"]
             })

    assert_receive {:request, %{method: :post, url: "https://app.autotouch.ai/api/leads/query"}}

    assert_receive {:request,
                    %{method: :put, url: "https://app.autotouch.ai/api/leads/lead_existing"} =
                      put_req}

    assert Jason.decode!(put_req.body) == %{"title" => "CRO"}
  end

  test "upsert_by_email/3 returns existing lead when no scalar updates are provided" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})

      body =
        Jason.encode!(%{
          "leads" => [
            %{"id" => "lead_same", "email" => "alex@acme.com", "title" => "VP"}
          ]
        })

      {:ok, %{status: 200, headers: [], body: body}}
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"id" => "lead_same", "title" => "VP"}} =
             Leads.upsert_by_email(client, "alex@acme.com")

    assert_receive {:request, %{method: :post}}
    refute_receive {:request, _}
  end

  test "upsert_by_email/3 creates a new lead when no exact email match exists" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})

      case {req.method, req.url} do
        {:post, "https://app.autotouch.ai/api/leads/query"} ->
          body =
            Jason.encode!(%{
              "leads" => [
                %{"id" => "lead_other", "email_addresses" => [%{"address" => "other@acme.com"}]}
              ]
            })

          {:ok, %{status: 200, headers: [], body: body}}

        {:post, "https://app.autotouch.ai/api/leads/"} ->
          {:ok, %{status: 201, headers: [], body: ~s({"id":"lead_new","email":"new@acme.com"})}}
      end
    end

    client = Client.new(api_key: "key", http_client: stub)

    assert {:ok, %{"id" => "lead_new"}} =
             Leads.upsert_by_email(client, "new@acme.com", %{first_name: "New"})

    assert_receive {:request, %{method: :post, url: "https://app.autotouch.ai/api/leads/query"}}

    assert_receive {:request,
                    %{method: :post, url: "https://app.autotouch.ai/api/leads/"} = create_req}

    assert Jason.decode!(create_req.body) == %{
             "email" => "new@acme.com",
             "first_name" => "New"
           }
  end

  test "delete/2 sends canonical selection payload to POST /leads/delete" do
    parent = self()

    stub = fn req ->
      send(parent, {:request, req})
      {:ok, %{status: 200, headers: [], body: ~s({"deleted":2})}}
    end

    client = Client.new(api_key: "key", http_client: stub)
    assert {:ok, %{"deleted" => 2}} = Leads.delete(client, ["lead_1", "lead_2"])

    assert_receive {:request, req}
    assert req.method == :post
    assert req.url == "https://app.autotouch.ai/api/leads/delete"

    assert Jason.decode!(req.body) == %{
             "selection" => %{
               "mode" => "ids",
               "ids" => ["lead_1", "lead_2"]
             }
           }

    assert {:ok, _} = Leads.delete(client, "lead_single")
    assert_receive {:request, single_req}

    assert Jason.decode!(single_req.body) == %{
             "selection" => %{"mode" => "ids", "ids" => ["lead_single"]}
           }

    assert {:error, %Error{type: :validation}} = Leads.delete(client, [])
  end
end
