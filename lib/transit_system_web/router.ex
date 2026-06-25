defmodule TransitSystemWeb.Router do
  use TransitSystemWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end
  pipeline :graphql do
    plug TransitSystemWeb.ContextPlug
  end

  scope "/api" do
    pipe_through :api

    get "/stops", TransitSystemWeb.StopController, :index
    get "/stops/:id", TransitSystemWeb.StopController, :show
    get "/routes", TransitSystemWeb.RouteController, :index
    get "/routes/:id", TransitSystemWeb.RouteController, :show
  end


  scope "/graphql" do
    pipe_through [:api, :graphql]

    forward "/", Absinthe.Plug, schema: TransitSystemWeb.Schema
  end

  scope "/graphiql" do
    pipe_through [:api, :graphql]

    forward "/", Absinthe.Plug.GraphiQL,
      schema: TransitSystemWeb.Schema,
      interface: :simple
  end
end
