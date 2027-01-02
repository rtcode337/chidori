defmodule ChidoriWeb.AllowedHosts do
  @moduledoc """
  要求の宛先（`Host`）を、エンドポイントの設定 `allowed_hosts`（`config/runtime.exs` が
  `PHX_ALLOWED_HOSTS` から決める）と見比べ、並んでいない名前で届いた要求を 400 で断ります。

  並べるのは名前だけ（ポートは見ない）。設定が空なら見比べず、どの名前で届いても通します ——
  既定で絞ると、後から付けた名前や IP で開いたときに締め出されるため。逆プロキシが
  `Host` を書き換えるなら、書き換えた先の名前も並べる。
  """

  import Plug.Conn

  require Logger

  @doc false
  def init(opts), do: opts

  @doc """
  並んでいない名前で届いた要求なら 400 で止めます（`halted`）。`hosts:` を渡すと、
  エンドポイントの設定の代わりにその並びで見比べます（テスト用）。
  """
  def call(conn, opts) do
    hosts = Keyword.get_lazy(opts, :hosts, fn -> allowed(conn.private[:phoenix_endpoint]) end)

    case hosts do
      [] ->
        conn

      hosts ->
        if normalize(conn.host) in Enum.map(hosts, &normalize/1) do
          conn
        else
          Logger.warning("知らない宛先への要求を断った: host=#{inspect(conn.host)}")
          conn |> send_resp(400, "") |> halt()
        end
    end
  end

  defp allowed(nil), do: []
  defp allowed(endpoint), do: endpoint.config(:allowed_hosts, [])

  # IPv6 の角括弧と大文字小文字、書き添えたポートを揃える
  defp normalize(host) do
    host = host |> String.trim() |> String.downcase()

    case URI.parse("//" <> host) do
      %URI{host: parsed} when is_binary(parsed) and parsed != "" -> parsed
      _other -> host
    end
    |> String.trim_leading("[")
    |> String.trim_trailing("]")
  end
end
