defmodule TransitSystemWeb.ContextPlug do
  @behaviour Plug

  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    context = build_context(conn)
    Absinthe.Plug.put_options(conn, context: context)
  end

  defp build_context(conn) do
    with ["Bearer " <> token] <- get_req_header(conn, "authorization"),
        {:ok, claims} <- decode_token(token),
        {:ok, user} <- get_user(claims) do
      %{current_user: user}
    else
      _ -> %{}
    end
  end

  defp decode_token(token) do
    case Base.decode64(token) do
      {:ok, decoded} ->
        case Jason.decode(decoded) do
          {:ok, claims} ->
            if claims["exp"] > System.system_time(:second) do
              {:ok, claims}
            else
              {:error, :expired}
            end
          _ ->
            {:error, :invalid}
          end
      _ ->
        {:error, :invalid}

    end
  end

  defp get_user(%{"user_id" => user_id}) do
    case TransitSystem.Repo.get(TransitSystem.User, user_id) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end

  defp get_user(_), do: {:error, :invalid}
end
