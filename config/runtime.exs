import Config

read_secret = fn path ->
  case File.read(path) do
    {:ok, content} -> String.trim(content)
    {:error, _} -> nil
  end
end

role = System.get_env("PG_USER", "migrator")

default_secret_path =
  case role do
    "app" -> "pg-hardened/.secrets/app_password"
    _ -> "pg-hardened/.secrets/migrator_password"
  end

password =
  System.get_env("PG_PASSWORD") ||
    read_secret.(System.get_env("PG_PASSWORD_FILE", default_secret_path))

repo_config =
  case System.get_env("DATABASE_URL") do
    nil ->
      [
        hostname: System.get_env("PG_HOST", "127.0.0.1"),
        port: String.to_integer(System.get_env("PG_PORT", "5432")),
        database: System.get_env("PG_DATABASE", "appdb"),
        username: role,
        password: password,
        pool_size: String.to_integer(System.get_env("PG_POOL_SIZE", "5"))
      ]

    url ->
      [
        url: url,
        pool_size: String.to_integer(System.get_env("PG_POOL_SIZE", "5"))
      ]
  end

config :veteran, Veteran.Repo, repo_config

if System.get_env("VETERAN_START_REPO") == "true" do
  config :veteran, start_repo: true
end
