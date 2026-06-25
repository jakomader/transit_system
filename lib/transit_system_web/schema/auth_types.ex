defmodule TransitSystemWeb.Schema.AuthTypes do
  use Absinthe.Schema.Notation

  object :user do
    field :id, non_null(:id)
    field :email, non_null(:string)
    field :role, :string
  end

  object :session do
    field :token, non_null(:string)
    field :user, non_null(:user)
  end

  input_object :register_input do
    field :email, non_null(:string)
    field :password, non_null(:string)
    field :role, :string, default_value: "user"
  end

  input_object :login_object do
    field :email, non_null(:string)
    field :password, non_null(:string)
  end
end
