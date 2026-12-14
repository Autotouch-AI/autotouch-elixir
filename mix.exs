defmodule Autotouch.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/Autotouch-AI/autotouch-elixir"

  def project do
    [
      app: :autotouch,
      version: @version,
      elixir: "~> 1.15",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: description(),
      package: package(),
      docs: docs(),
      source_url: @source_url,
      homepage_url: "https://www.autotouch.ai"
    ]
  end

  def application do
    [
      extra_applications: [:logger, :inets, :ssl, :public_key]
    ]
  end

  defp deps do
    [
      {:jason, "~> 1.4"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp description do
    "Official Elixir SDK for Autotouch AI — manage leads, contact channels, and companies via the Autotouch REST API."
  end

  defp package do
    [
      name: "autotouch",
      licenses: ["MIT"],
      files: ~w(lib .formatter.exs mix.exs README.md CHANGELOG.md LICENSE),
      links: %{
        "Homepage" => "https://www.autotouch.ai",
        "Documentation" => "https://www.autotouch.ai/docs/api/quickstart",
        "Integrations" => "https://www.autotouch.ai/integrations",
        "GitHub" => @source_url
      }
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: ["README.md", "CHANGELOG.md"]
    ]
  end
end
