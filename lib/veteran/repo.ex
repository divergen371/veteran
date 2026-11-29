defmodule Veteran.Repo do
  use Ecto.Repo,
    otp_app: :veteran,
    adapter: Ecto.Adapters.Postgres
end
