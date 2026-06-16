defmodule TransitSystem.Repo do
  use Ecto.Repo,
    otp_app: :transit_system,
    adapter: Ecto.Adapters.Postgres
end
