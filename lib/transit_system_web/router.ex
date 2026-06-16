defmodule TransitSystemWeb.Router do
  use TransitSystemWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", TransitSystemWeb do
    pipe_through :api
  end
end
