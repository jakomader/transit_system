defmodule TransitSystem.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      TransitSystemWeb.Telemetry,
      TransitSystem.Repo,
      {DNSCluster, query: Application.get_env(:transit_system, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: TransitSystem.PubSub},
      {TransitSystem.FeedImporterGenServer, []},
      # Start a worker by calling: TransitSystem.Worker.start_link(arg)
      # {TransitSystem.Worker, arg},
      # Start to serve requests, typically the last entry
      TransitSystemWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: TransitSystem.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    TransitSystemWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
