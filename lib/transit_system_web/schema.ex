defmodule TransitSystemWeb.Schema do
  use Absinthe.Schema

  import_types(TransitSystemWeb.Schema.Types)
  import_types(TransitSystemWeb.Schema.AuthTypes)

  alias TransitSystem.Repo
  import Ecto.Query

  query do
    @desc "Get list of stops"
    field :stops, list_of(:stop) do
      resolve(fn _, _ ->
        stops = Repo.all(TransitSystem.Stop)
        {:ok, stops}
      end)
    end

    @desc "Get a singe stop"
    field :stop, :stop do
      arg(:stop_id, non_null(:id))

      resolve(fn %{stop_id: stop_id}, _ ->
        case Repo.get(TransitSystem.Stop, stop_id) do
          nil -> {:error, "Stop not found"}
          stop -> {:ok, stop}
        end
      end)
    end

    @desc "Getting list of routes with search, filtering or sorting"
    field :routes, list_of(:route) do
      arg(:transport_type, :string)
      arg(:search_short_name, :string)
      arg(:search_long_name, :string)
      arg(:sort_by, :string)
      arg(:limit, :integer)
      arg(:offset, :integer)

      resolve(fn args, _ ->
        routes =
          TransitSystem.RouteQueries.list_routes(
            transport_type: args[:transport_type],
            search_short_name: args[:search_short_name],
            search_long_name: args[:search_long_name],
            sort_by: args[:sort_by],
            limit: args[:limit],
            offset: args[:offset]
          )

          {:ok, routes}
      end)
    end

    @desc "Get a single route with details"
    field :route, :route do
      arg(:route_id, non_null(:id))

      resolve(fn %{route_id: route_id}, _ ->
        try do
          route = TransitSystem.RouteQueries.get_route_with_det(route_id)
          {:ok, route}
        rescue
          Ecto.NoResultsError -> {:error, "route was not found"}
        end
      end)
    end

    @desc "Get schedule for a route"
    field :schedule, list_of(:stop_time) do
      arg(:route_id, non_null(:id))

      resolve(fn %{route_id: route_id}, _ ->
        schedule =
          from(st in TransitSystem.StopTime,
            join: t in TransitSystem.Trip,
            on: t.trip_id == st.trip_id,
            where: t.route_id == ^route_id,
            order_by: [asc: st.departure_time_sec]
          )
          |> Repo.all()

        {:ok, schedule}
      end)
    end

    @desc "Get trips"
    field :trips, list_of(:trip) do
      arg(:route_id, :id)

      resolve(fn args, _ ->
        query =
          case args[:route_id] do
            nil -> TransitSystem.Trip
            route_id -> from(t in TransitSystem.Trip, where: t.route_id == ^route_id)
          end

        trips = Repo.all(query)
        {:ok, trips}
      end)
    end
    @desc "Find best trips between two stops (combinatorial)"
    field :find_trips, list_of(:trip_option) do
      arg(:from_stop_id, non_null(:id))
      arg(:to_stop_id, non_null(:id))
      arg(:limit, :integer, default_value: 3)

      resolve(fn args, _ ->
        trips =
          TransitSystem.TripPlanner.find_trips(
            args.from_stop_id,
            args.to_stop_id,
            limit: args.limit
          )

        {:ok, trips}
      end)
    end
    @desc "Get current user"
    field :me, :user do
      resolve(fn _, %{context: context} ->
        case Map.get(context, :current_user) do
          nil -> {:error, "Not authenticated"}
          user -> {:ok, user}
        end
      end)
    end
  end

  mutation do
    @desc "Create a stop"
    field :create_stop, :stop do
      arg(:input, non_null(:stop_input))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{input: input}, _ ->
        case get_active_feed_version_id() do
          nil ->
            {:error, "No active feed version found"}

          feed_version_id ->
            attrs =
              input
              |> Map.put(:stop_id, System.system_time(:millisecond))
              |> Map.put(:feed_version_id, feed_version_id)

            %TransitSystem.Stop{}
            |> TransitSystem.Stop.changeset(attrs)
            |> Repo.insert()
            |> case do
              {:ok, stop} -> {:ok, stop}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end

    @desc "Update a stop"
    field :update_stop, :stop do
      arg(:stop_id, non_null(:id))
      arg(:input, non_null(:stop_input))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{stop_id: stop_id, input: input}, _ ->
        case Repo.get(TransitSystem.Stop, stop_id) do
          nil ->
            {:error, "Stop not found"}

          stop ->
            stop
            |> TransitSystem.Stop.changeset(input)
            |> Repo.update()
            |> case do
              {:ok, stop} -> {:ok, stop}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end

    @desc "Delete a stop"
    field :delete_stop, :boolean do
      arg(:stop_id, non_null(:id))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{stop_id: stop_id}, _ ->
        case Repo.get(TransitSystem.Stop, stop_id) do
          nil ->
            {:error, "Stop not found"}

          stop ->
            case Repo.delete(stop) do
              {:ok, _} -> {:ok, true}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end

    @desc "Create a route"
    field :create_route, :route do
      arg(:input, non_null(:route_input))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{input: input}, _ ->
        case get_active_feed_version_id() do
          nil ->
            {:error, "No active feed version found"}

          feed_version_id ->
            attrs =
              input
              |> Map.put(:route_id, System.system_time(:millisecond))
              |> Map.put(:feed_version_id, feed_version_id)

            %TransitSystem.Route{}
            |> TransitSystem.Route.changeset(attrs)
            |> Repo.insert()
            |> case do
              {:ok, route} -> {:ok, route}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end

    @desc "Update a route"
    field :update_route, :route do
      arg(:route_id, non_null(:id))
      arg(:input, non_null(:route_input))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{route_id: route_id, input: input}, _ ->
        case Repo.get(TransitSystem.Route, route_id) do
          nil ->
            {:error, "Route not found"}

          route ->
            route
            |> TransitSystem.Route.changeset(input)
            |> Repo.update()
            |> case do
              {:ok, route} -> {:ok, route}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end

    @desc "Delete a route"
    field :delete_route, :boolean do
      arg(:route_id, non_null(:id))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{route_id: route_id}, _ ->
        case Repo.get(TransitSystem.Route, route_id) do
          nil ->
            {:error, "Route not found"}

          route ->
            case Repo.delete(route) do
              {:ok, _} -> {:ok, true}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end

    @desc "Create a trip"
    field :create_trip, :trip do
      arg(:input, non_null(:trip_input))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{input: input}, _ ->
        case get_active_feed_version_id() do
          nil ->
            {:error, "No active feed version found"}

          feed_version_id ->
            attrs =
              input
              |> Map.put(:trip_id, System.system_time(:millisecond))
              |> Map.put(:feed_version_id, feed_version_id)

            %TransitSystem.Trip{}
            |> TransitSystem.Trip.changeset(attrs)
            |> Repo.insert()
            |> case do
              {:ok, trip} -> {:ok, trip}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end
    @desc "Update a trip"
    field :update_trip, :trip do
      arg(:trip_id, non_null(:id))
      arg(:input, non_null(:trip_input))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{trip_id: trip_id, input: input}, _ ->
        case Repo.get(TransitSystem.Trip, trip_id) do
          nil ->
            {:error, "Trip not found"}

          trip ->
            trip
            |> TransitSystem.Trip.changeset(input)
            |> Repo.update()
            |> case do
              {:ok, trip} -> {:ok, trip}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end

    @desc "Delete a trip"
    field :delete_trip, :boolean do
      arg(:trip_id, non_null(:id))
      middleware(TransitSystemWeb.Middleware.Auth)

      resolve(fn %{trip_id: trip_id}, _ ->
        case Repo.get(TransitSystem.Trip, trip_id) do
          nil ->
            {:error, "Trip not found"}

          trip ->
            case Repo.delete(trip) do
              {:ok, _} -> {:ok, true}
              {:error, changeset} -> {:error, format_errors(changeset)}
            end
        end
      end)
    end
    @desc "Register a new user"
    field :register, :session do
      arg(:input, non_null(:register_input))

      resolve(fn %{input: input}, _ ->
        %TransitSystem.User{}
        |> TransitSystem.User.changeset(input)
        |> Repo.insert()
        |> case do
          {:ok, user} ->
            token = generate_token(user)
            {:ok, %{token: token, user: user}}

          {:error, changeset} ->
            {:error, format_errors(changeset)}
        end
      end)
    end

    @desc "Login"
    field :login, :session do
      arg(:input, non_null(:login_input))

      resolve(fn %{input: %{email: email, password: password}}, _ ->
        case Repo.get_by(TransitSystem.User, email: email) do
          nil ->
            {:error, "Invalid credentials"}

          user ->
            if Bcrypt.verify_pass(password, user.password_hash) do
              token = generate_token(user)
              {:ok, %{token: token, user: user}}
            else
              {:error, "Invalid credentials"}
            end
        end
      end)
    end
  end

def context(ctx) do
    loader =
      Dataloader.new()
      |> Dataloader.add_source(TransitSystem.Repo, Dataloader.Ecto.new(TransitSystem.Repo))

    Map.put(ctx, :loader, loader)
  end

  def plugins do
    [Absinthe.Middleware.Dataloader] ++ Absinthe.Plugin.defaults()
  end

  defp generate_token(user) do
    payload = %{
      user_id: user.id,
      email: user.email,
      role: user.role,
      exp: System.system_time(:second) + 86400
    }

    Jason.encode!(payload) |> Base.encode64()
  end

  defp format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
    |> Enum.map(fn {field, messages} -> "#{field}: #{Enum.join(messages, ", ")}" end)
    |> Enum.join("; ")
  end

  defp get_active_feed_version_id do
    query = from(fv in TransitSystem.FeedVersion, where: fv.is_active == true, select: fv.id, limit: 1)
    case Repo.one(query) do
      nil ->
        fallback_query = from(fv in TransitSystem.FeedVersion, order_by: [desc: fv.id], select: fv.id, limit: 1)
        Repo.one(fallback_query)
      id ->
        id
    end
  end
end
