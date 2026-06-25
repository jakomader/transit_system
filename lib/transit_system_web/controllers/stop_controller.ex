defmodule TransitSystemWeb.StopController do
  use TransitSystemWeb, :controller

  alias TransitSystem.Repo
  alias TransitSystem.Stop

  def index(conn, _params) do
    stops = Repo.all(Stop)
    json(conn, %{data: stops})
  end

  def show(conn, %{"id" => stop_id}) do
    case Repo.get(Stop, stop_id) do
      nil -> conn |> put_status(:not_found) |> json(%{error: "stop not found"})
      stop -> json(conn, %{data: stop})
    end
  end
end
