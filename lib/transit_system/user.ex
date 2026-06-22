defmodule TransitSystem.User do
  use Ecto.Schema
  import Ecto.Changeset

  schema "users" do
    field :email, :string
    field :password_hash, :string
    field :password, :string, virtual: true
    field :role, :string # ~ "admin" or "user"
    timestamps()
  end

  def changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :password, :role])
    |> validate_required([:email, :password, :role])
    |> validate_format(:email, ~r/@/)
    |> unique_constraints(:email)
    |> hash_password()
  end

  def hash_password(%Ecto.Changeset{valid?: true, changes: %{password: password}} = changeset) do
    put_change(changeset, :hash_password, Bcrypt.hash_pwd_salt(password))
  end

  #No changes -> ignore
  def hash_password(changeset), do: changeset
end
