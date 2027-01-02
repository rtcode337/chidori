defmodule ChidoriWeb.AllowedHostsTest do
  @moduledoc "宛先の名前の見比べ（`ChidoriWeb.AllowedHosts`）。並べたときだけ効くこと。"

  use ChidoriWeb.ConnCase, async: true

  @moduletag :capture_log

  defp call(host, hosts) do
    build_conn()
    |> Map.put(:host, host)
    |> ChidoriWeb.AllowedHosts.call(hosts: hosts)
  end

  test "並べていなければ、どの名前でも通す" do
    refute call("anything.example", []).halted
  end

  test "並べた名前だけ通し、ほかは 400 で断る" do
    hosts = ["chidori.example.com", "192.0.2.10", "[::1]"]

    refute call("chidori.example.com", hosts).halted
    refute call("CHIDORI.example.com", hosts).halted
    refute call("192.0.2.10", hosts).halted
    refute call("::1", hosts).halted

    conn = call("other.example", hosts)
    assert conn.halted
    assert conn.status == 400
  end

  # 既定（テストの設定）では並べていないので、画面はどの名前でも開ける
  test "既定の設定では画面を開ける", %{conn: conn} do
    assert conn
           |> Map.put(:host, "anything.example")
           |> get("/manifest.webmanifest")
           |> Map.get(:status) == 200
  end
end
