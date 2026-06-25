defmodule TransitSystemWeb.Middleware.Auth do
  @behaviour Absinthe.Middleware

  def call(resolution, _config) do
    case Map.get(resolution.context, :current_user) do
      nil ->
        resolution
        |> Absinthe.Resolution.put_result({:error, "Not authenticated"})
        |> Map.update!(:middleware, fn _ -> [] end)

      _user ->
        resolution
    end
  end
end
