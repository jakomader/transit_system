defmodule TransitSystemWeb.RouteController do
  use TransitSystemWeb, :controller

  alias TransitSystem.RouteQueries

  def index(conn, params) do
    routes = RouteQueries.list_routes(
        transport_type: params["transport_type"],
        search_short_name: params["search_short_name"],
        search_long_name: params["search_long_name"],
        sort_by: params["sort_by"],
        limit: parse_int(params["limit"]),
        offset: parse_int(params["offset"])
    )

    json(conn, %{data: routes})
  end

  def show(conn, %{"id" => route_id}) do
    try do
      route = RouteQueries.get_route_with_det(route_id)
      json(conn, %{data: route})
    rescue
      Ecto.NoResultsError -> conn |> put_status(:not_found) |> json(%{error: "Route not found"})
    end
  end

  defp parse_int(nil), do: nil
  defp parse_int(val) do
    case Integer.parse(val) do
      {n, _} -> n
      :error -> nil
    end
  end
end
