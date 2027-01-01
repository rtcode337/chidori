defmodule ChidoriWeb.RelationsLiveTest do
  use ChidoriWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias ChidoriWeb.RelationsLive

  # 図は 1 つのプロセスが持ち続けるので、ほかのテスト（別のファイルも）が読ませた図や状態が
  # 残っていると、実行順で結果が変わる。毎回、読み込み前の状態から始める
  setup do
    restart_relations()
  end

  test "対象なしで開くと芸術家の図（関連図はどれも趣味の段に並ぶ）", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations")

    assert html =~ "芸術家"
    refute html =~ ~s(id="relation-tabs")
    assert html =~ ~s(id="dataset-tabs")
  end

  test "芸能人の図は趣味の段の「芸能人」、映画の図は映画のタブの中", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations?view=people")
    assert html =~ ~r|href="/relations\?view=people"[^>]*class="selected"[^>]*>\s*芸能人|
    refute html =~ ~s(id="movie-tabs")

    # 映画の図を開くと、趣味の段は「映画」に印が付き、中の四角い札は「関連図」
    {:ok, _live, html} = live(conn, ~p"/relations?view=films")
    assert html =~ ~r|href="/news\?view=chidori_movies"[^>]*class="selected"[^>]*>\s*映画|
    [_, tabs] = String.split(html, ~s(id="movie-tabs"), parts: 2)
    [tabs, _] = String.split(tabs, "</nav>", parts: 2)
    assert tabs =~ ~r|href="/relations\?view=films"[^>]*class="selected"|

    # 映画の関連図は段のタブにはしない（映画のタブの中だけ）
    [_, hobby_tabs] = String.split(html, ~s(id="dataset-tabs"), parts: 2)
    [hobby_tabs, _] = String.split(hobby_tabs, "</nav>", parts: 2)
    refute hobby_tabs =~ "view=films"
  end

  test "芸術家の図は趣味の段に並び、頭のメニューは「趣味」を選んだ状態", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations?view=painters")

    assert html =~ "芸術家"
    refute html =~ ~s(id="relation-tabs")
    assert html =~ ~s(id="dataset-tabs")
    assert html =~ ~r|class="active" href="/news\?view=chidori_movies"|
    assert html =~ ~r|href="/relations\?view=painters"[^>]*class="selected"|

    # 趣味の段から映画・Pi-hole へも行ける
    assert html =~ ~s(href="/news?view=chidori_movies")
    assert html =~ ~s(href="/datasets?view=pihole")

    # 収集の画面では「網羅」の段（図とデータが並ぶ）
    {:ok, _live, html} = live(conn, ~p"/collect/relations?view=painters")
    refute html =~ ~s(id="dataset-tabs")
    assert html =~ ~s(href="/collect/datasets?view=books")
    assert html =~ ~r|href="/collect/relations\?view=painters"[^>]*class="selected"[^>]*>\s*芸術家|
    [_, collect_tabs] = String.split(html, ~s(id="collect-tabs"), parts: 2)
    [collect_tabs, _] = String.split(collect_tabs, "</nav>", parts: 2)

    assert collect_tabs =~
             ~r|href="/collect/relations\?view=painters"[^>]*class="selected"[^>]*>\s*網羅|
  end

  test "芸能人の関連図を表示する", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations?view=people")

    assert html =~ "芸能人のつながり"

    # **表示例の図は描かない。** 本物と見分けが付かないので、読み込みが終わるまで
    # 手書きの関連図が出て「これは何」になる（実際にそう言われた）
    assert html =~ "まだ読み込んでいません"
    refute html =~ "松田優作"
  end

  test "映画の図には見た映画を足す欄を出さず（見た映画のページへ移した）、引き継ぎの様子は収集の画面に回す",
       %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations?view=films")

    assert html =~ "映画のつながり"
    refute html =~ "見た映画を足す"
    assert html =~ ~s(href="/news?view=chidori_movies&amp;section=seen")
    refute html =~ "最新情報からの引き継ぎ"
    refute html =~ ~s(id="settings-toggle")
    assert html =~ ~s(href="/collect/relations?view=films")
  end

  test "映画の図は開くたびに取るので取得の行を出さず、切り替えは中身の頭に置く", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations?view=films")

    refute html =~ "最新の情報を取得"
    refute html =~ "最後に取得"
    assert RelationsLive.refresh_on_open?("films")
    refute RelationsLive.refresh_on_open?("painters")

    # 見出しは最新などと同じ（違うと切り替えの札の位置がずれる）。図の説明は切り替えの下
    {:ok, _live, latest} = live(conn, ~p"/news?view=chidori_movies")
    assert movie_intro(html) == movie_intro(latest)
    {tabs, _} = :binary.match(html, ~s(id="movie-tabs"))
    {film_intro, _} = :binary.match(html, "film-intro")
    assert tabs < film_intro

    # ほかの図は今までどおり押したときだけ取る
    {:ok, _live, html} = live(conn, ~p"/relations?view=painters")
    assert html =~ "最新の情報を取得"
  end

  test "映画の収集の画面に、引き継ぎの様子を出す（時刻は収集の画面の表で決める）", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/collect/relations?view=films")

    assert html =~ "映画のつながり"
    assert html =~ "最新情報からの引き継ぎ"
    assert html =~ "まだ頼んでいません"
    assert html =~ "時刻を決めていないので、頼みません"
    assert html =~ ~s(href="/settings?tab=chiezo")
    # 収集の画面には図も、見た映画を足す欄も出さない
    refute html =~ "見た映画を足す"
    refute html =~ "relation-canvas"
    assert html =~ ~s(href="/relations?view=films")
  end

  test "映画の収集の画面に、絵の無い作品の絵を探してもらう口を出す", %{conn: conn} do
    {:ok, live, html} = live(conn, ~p"/collect/relations?view=films")
    assert html =~ ~s(id="film-images")

    # 頼めたら口を引っ込める（取り込みが終わるまで数は変わらない）
    send(live.pid, {:images_asked, {:ok, 50}})
    html = render(live)
    assert html =~ "50 本の絵を探すよう頼みました"
    refute html =~ ~s(phx-click="fill_images")

    # 頼めなかったときは理由を出す
    send(live.pid, {:images_asked, {:error, :chiezo_not_configured}})
    assert render(live) =~ "頼めませんでした"

    # 図を見る画面とほかの図には出さない
    {:ok, _live, html} = live(conn, ~p"/relations?view=films")
    refute html =~ ~s(id="film-images")
    {:ok, _live, html} = live(conn, ~p"/collect/relations?view=people")
    refute html =~ ~s(id="film-images")
  end

  test "探すときは大文字と小文字、全角と半角を区別しない" do
    assert RelationsLive.fold("ＳＴＡＲ Ｗａｒｓ") == RelationsLive.fold("star wars")
    assert String.contains?(RelationsLive.fold("スター・ウォーズ STAR WARS"), RelationsLive.fold("Star"))
  end

  test "芸術家の関連図を開ける", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations?view=painters")

    assert html =~ "芸術家"

    # **誰が出るかは Chiezo 次第**なので、名前では見ない（前のテストが読み込んだ図が
    # 残っていると落ちる）。切り替わったことは、見出しと図の器で分かる
    assert html =~ "relation-canvas"
    assert html =~ "様式の色" or html =~ "この図の見方"
  end

  test "主演から飛んできたら、図が届いたときにその人へ寄って詳細を開く", %{conn: conn} do
    {:ok, live, _html} =
      live(conn, ~p"/relations?#{%{"view" => "people", "focus" => "三船敏郎"}}")

    graph =
      Chidori.Relations.Graph.from_docs(
        [%{"title" => "三船敏郎", "tags" => ~w(芸能人 種別:俳優 年代:1920-1997)}],
        Chidori.Relations.People.graph_spec()
      )

    send(live.pid, {:relation_updated, Map.merge(Chidori.Relations.current("people"), graph)})

    assert render(live) =~ ~s(<strong id="artwork-name">三船敏郎</strong>)
  end

  test "映画の図で同じ監督の線を 1 回押すとその監督の作品だけを立たせ、2 回目で詳細を開く", %{conn: conn} do
    {:ok, live, _html} = live(conn, ~p"/relations?view=films")

    graph =
      Chidori.Relations.Graph.from_docs(
        [
          %{"title" => "東京物語", "tags" => ~w(映画 監督:小津安二郎 年代:1953 国:日本 主演:笠智衆)},
          %{"title" => "秋刀魚の味", "tags" => ~w(映画 監督:小津安二郎 年代:1962 国:日本 主演:笠智衆)},
          %{"title" => "七人の侍", "tags" => ~w(映画 監督:黒澤明 年代:1954 国:日本)}
        ],
        Chidori.Relations.Films.graph_spec()
      )

    # 表示例ではなく、読み込んだ図として渡す（表示例の図は描かない）
    relation =
      Chidori.Relations.current("films")
      |> Map.merge(graph)
      |> Map.merge(%{sample?: false, status: :ready})

    send(live.pid, {:relation_updated, relation})
    render(live)

    edge = Enum.find(graph.edges, &(&1.kind == :director))

    click = fn ->
      render_click(live, "show_edge", %{
        "from" => edge.from,
        "to" => edge.to,
        "kind" => "director"
      })
    end

    # 1 回目は立たせるだけ（札と同じ押し方）。詳細はまだ開かない
    html = click.()
    assert html =~ "has-pick"
    refute html =~ ~s(id="edge-name")

    # 立つのは小津安二郎の 2 本だけ（七人の侍は沈む）
    near =
      for [_, name] <-
            Regex.scan(
              ~r|<g[^>]*class="relation-node[^"]*is-near[^"]*"[^>]*phx-value-name="([^"]*)"|s,
              html
            ),
          do: name

    assert Enum.sort(near) == Enum.sort(["東京物語", "秋刀魚の味"])

    # もう一度押すと詳細
    assert click.() =~ ~s(id="edge-name")
  end

  test "アプリでは、図の縦か横の間隔を広げて、画面の縦横比に合わせる" do
    films =
      for n <- 1..12 do
        country = if rem(n, 3) == 0, do: "アメリカ", else: "日本"
        %{"title" => "作品#{n}", "tags" => ["映画", "年代:#{1950 + n}", "国:#{country}"]}
      end

    graph = Chidori.Relations.Graph.from_docs(films, Chidori.Relations.Films.graph_spec())
    plain = %{style_filter: nil, changed_only: false, review_filter: nil}
    assert RelationsLive.shown(graph, plain) == graph

    spread = fn shown, key -> shown.nodes |> Enum.map(& &1[key]) |> Enum.min_max() end
    span = fn shown, key -> shown |> spread.(key) |> then(fn {from, to} -> to - from end) end
    order = fn shown, key -> shown.nodes |> Enum.sort_by(& &1[key]) |> Enum.map(& &1.name) end

    tall = RelationsLive.shown(graph, Map.put(plain, :room_ratio, 2.0))
    wide = RelationsLive.shown(graph, Map.put(plain, :room_ratio, 0.25))

    # 縦長の画面では縦に、横長の画面では横に広がる
    assert tall.width == graph.width
    assert span.(tall, :y) > span.(graph, :y)
    assert wide.width > graph.width
    assert span.(wide, :x) > span.(graph, :x)

    for {shown, ratio} <- [{tall, 2.0}, {wide, 0.25}] do
      assert_in_delta shown.height / shown.width, ratio, 0.001

      # 札は図の内側に収まり、並びの順も札の大きさも変わらない
      {left, right} = spread.(shown, :x)
      {top, bottom} = spread.(shown, :y)
      assert left > 0 and right < shown.width and top > 0 and bottom < shown.height
      for key <- [:x, :y], do: assert(order.(shown, key) == order.(graph, key))

      for {before, now} <- Enum.zip(graph.nodes, shown.nodes) do
        assert Map.drop(now, [:x, :y]) == Map.drop(before, [:x, :y])
      end

      # 国の帯は札と一緒に広がり、右端まで届く
      last = Enum.max_by(shown.bands, & &1.x)
      assert_in_delta last.x + last.width, shown.width, 1.0

      for node <- shown.nodes do
        band = Enum.find(shown.bands, &(&1.band == node.band))
        assert node.x > band.x and node.x < band.x + band.width
      end
    end
  end

  test "映画の図だけのアプリは、図と道具だけを出し、絞り込みは枠で開く", %{conn: conn} do
    {:ok, live, html} = live(conn, ~p"/films")

    assert html =~ ~r|class="relation-canvas[^"]*is-app is-full"|
    refute html =~ "page-head"
    refute html =~ "この図の見方"
    refute html =~ "全画面で見る"
    refute html =~ ~s(id="graph-filters")
    # ホーム画面から開いたときは、戻る先が無い
    refute html =~ "app-back"

    html = live |> element("button", "絞込") |> render_click()
    assert html =~ ~s(id="graph-filters")
    assert html =~ ~s(id="fame-floor")

    html = live |> element("#graph-filters button", "閉じる") |> render_click()
    refute html =~ ~s(id="graph-filters")

    # 詳細から収集の画面へは出ない
    refute render_click(live, "close_work", %{}) =~ "/collect/"

    # Chidori の画面から開いたときは、戻る口がある
    {:ok, _live, html} = live(conn, ~p"/films?from=chidori")
    assert html =~ ~s(class="app-back")

    # いつもの画面には入口があり、絞り込みは図の下に並んだまま
    {:ok, _live, html} = live(conn, ~p"/relations?view=films")
    assert html =~ ~s(href="/films?from=chidori")
    assert html =~ ~s(id="fame-floor")
    refute html =~ ~s(class="artwork app-filters")
  end

  test "隠した作品をまたいでつなぎ直した線も、2 回押すと詳細を開く", %{conn: conn} do
    {:ok, live, _html} = live(conn, ~p"/relations?view=films")

    film = fn title, year, views ->
      %{
        "title" => title,
        "tags" => ["映画", "監督:小津安二郎", "年代:#{year}", "国:日本"],
        "extra" => %{"pageviews_median" => views}
      }
    end

    # 真ん中の 1 本は知名度の下限（月 1 万）に満たないので隠れ、両端が直につながる
    graph =
      Chidori.Relations.Graph.from_docs(
        [film.("東京物語", 1953, 50_000), film.("早春", 1956, 100), film.("秋刀魚の味", 1962, 40_000)],
        Chidori.Relations.Films.graph_spec()
      )

    relation =
      Chidori.Relations.current("films")
      |> Map.merge(graph)
      |> Map.merge(%{sample?: false, status: :ready})

    send(live.pid, {:relation_updated, relation})
    html = render(live)
    refute html =~ ~s(phx-value-name="早春")

    [{from, to}] =
      for [_, from, to] <-
            Regex.scan(
              ~r|class="edge-target"[^>]*phx-value-from="([^"]*)"[^>]*phx-value-to="([^"]*)"[^>]*phx-value-kind="director"|s,
              html
            ),
          do: {from, to}

    # もとの図にこの線は無い（隠した 1 本を挟んでいた）
    refute Enum.any?(graph.edges, &(&1.from == from and &1.to == to))

    click = fn ->
      render_click(live, "show_edge", %{"from" => from, "to" => to, "kind" => "director"})
    end

    assert click.() =~ "has-pick"
    assert click.() =~ ~s(id="edge-name")
  end

  test "収集の画面には図を取り直す口を出さない（図を描かない）", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/collect/relations?view=painters")
    assert html =~ "芸術家の設定"
    refute html =~ "最新の情報を取得"

    {:ok, _live, html} = live(conn, ~p"/relations?view=painters")
    assert html =~ "最新の情報を取得"
  end

  test "関連図の収集の画面に、この図の収集の最近の回を出す", %{conn: conn} do
    System.put_env("CHIEZO_BASE_URL", "http://chiezo.test")
    on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)

    Chidori.HttpStub.stub(fn %{url: url} ->
      if url =~ "/v1/collect/changes?" and url =~ ~r/name=chidori_painters(&|$)/,
        do:
          Chidori.HttpStub.ok(
            Jason.encode!(%{
              "changes" => [
                %{
                  "at" => "2026-10-24T03:07:51+00:00",
                  "status" => "ok",
                  "sweep" => "ざっと見る",
                  "added" => 0,
                  "updated" => 1,
                  "removed" => 0,
                  "updated_titles" => ["クロード・モネ"]
                }
              ]
            })
          ),
        else:
          if(url =~ "/v1/collect/chidori_painters/diff?",
            do:
              Chidori.HttpStub.ok(
                Jason.encode!(%{
                  "what" => "rewritten",
                  "compared" => "kept",
                  "changed_by" => "ざっと見る",
                  "now_stamp" => "20261024030751",
                  "before_stamp" => "",
                  "tags_added" => ["様式:印象派"],
                  "tags_removed" => [],
                  "extra" => [%{"key" => "fame_scale", "before" => "1.0", "after" => "1.4"}],
                  "body_diff" => ["@@ -1 +1 @@", "-旧い説明", "+新しい説明"],
                  "body_full" => ""
                })
              ),
            else:
              Chidori.HttpStub.ok(~s({"collections":[],"backends":[],"results":[],"changes":[]}))
          )
    end)

    {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
    assert wait_until(fn -> render(live) =~ "クロード・モネ" end)
    html = render(live)
    assert html =~ "最近の回"
    assert html =~ "ざっと見る"

    # 見出しを押すと、Chiezo の管理画面へ飛ばずにこの画面の上で変更が開く
    live |> element(~s(button.doc-diff-link[phx-value-title="クロード・モネ"])) |> render_click()
    assert wait_until(fn -> render(live) =~ "新しい説明" end)
    html = render(live)
    assert html =~ "クロード・モネ の変更"
    assert html =~ "「ざっと見る」が書き換えたもの"
    assert html =~ "様式:印象派"
    assert html =~ "1.0 → 1.4"
    assert html =~ ~s(<span class="removed">-旧い説明)

    refute live |> element(~s(#doc-diff button[phx-click="close"])) |> render_click() =~
             "新しい説明"
  end

  test "知らない種類は芸術家の図に丸める", %{conn: conn} do
    {:ok, _live, html} = live(conn, ~p"/relations?view=%2E%2E%2F")

    assert html =~ "芸術家"
  end

  test "開くたびに Chiezo へ聞きに行かない", %{conn: conn} do
    # 8,000 人ぶんを読むので数秒かかるのに、Chiezo の側は数時間に 1 度しか動かない。
    # 開いた回数だけ待たされる意味が無い
    System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
    on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)
    restart_relations()
    test_pid = self()

    Chidori.HttpStub.stub(fn
      %{url: "http://chiezo.test:7010/v1/ai/backends"} ->
        Chidori.HttpStub.ok(~s({"backends":[]}))

      %{url: url} ->
        send(test_pid, {:asked, url})
        Chidori.HttpStub.ok(~s({"results":[],"total":0}))
    end)

    {:ok, _live, _html} = live(conn, ~p"/relations?view=painters")
    assert_receive {:asked, _url}, 2_000
    assert wait_until(fn -> Chidori.Relations.current("painters").checked_at != nil end)

    # 2 回目に開いても聞きに行かない
    flush()
    {:ok, live, html} = live(conn, ~p"/relations?view=painters")
    refute_receive {:asked, _url}, 300
    assert html =~ "最新の情報を取得"

    # 押したときだけ取りに行く
    live |> element("button", "最新の情報を取得") |> render_click()
    assert_receive {:asked, _url}, 2_000
  end

  # 札を開く。**1 回目は目立たせるだけ**で、2 回目で詳細が開く
  defp open_node(live, name) do
    live |> element(~s|[phx-value-name="#{name}"]|) |> render_click()
    live |> element(~s|[phx-value-name="#{name}"]|) |> render_click()
  end

  defp flush do
    receive do
      _message -> flush()
    after
      0 -> :ok
    end
  end

  describe "押した合図" do
    test "開いたときの読み直し中は、押せるまま", %{conn: conn} do
      # **読むだけなので止める理由が無い。** 一緒くたに :loading で止めていた頃は、
      # 開くたびに数秒ボタンが押せず、しかも「送っています」と嘘が出ていた
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)
      # 開いたときに読みに行くのは、まだ 1 度も読めていないときだけ。
      # 前のテストが読んでいると、このテストの合図が来ない
      restart_relations()
      test_pid = self()

      Chidori.HttpStub.stub(fn
        # **止めるのは図を読むところだけ。** 相手の一覧は別に引いているので、
        # そちらまで止めると、解放し忘れが次のテストへ持ち越す
        %{url: "http://chiezo.test:7010/v1/ai/backends"} ->
          Chidori.HttpStub.ok(~s({"backends":[]}))

        # 設定欄を開いたときに読む収集の設定も止めない（止めるのは図の読み直しだけ）
        %{url: "http://chiezo.test:7010/v1/collect" <> _rest} ->
          Chidori.HttpStub.ok(~s({"collections":[]}))

        _request ->
          # 応答を止めたまま、止めている自分を教える（終わらせるのはテスト側）
          send(test_pid, {:asked, self()})

          receive do
            :go -> Chidori.HttpStub.ok(~s({"results":[],"total":0}))
          after
            5_000 -> {:error, :timeout}
          end
      end)

      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)

      assert_receive {:asked, worker}, 2_000

      # 読み直しの最中でも、ボタンは押せるまま（ボタンそのものを見る —— ページ全体で
      # 探すと、関係ない要素の disabled まで拾う）
      button = live |> element("form[phx-submit=collect] button") |> render()
      assert button =~ "収集の設定を更新"
      refute button =~ "disabled"

      # 止めたままにすると、次のテストへ :loading のまま持ち越す。
      # 1 回の読み直しで何度か聞きに行くので、続きも残らず解放する
      send(worker, :go)

      assert wait_until(fn ->
               receive do
                 {:asked, pid} -> send(pid, :go)
               after
                 0 -> :ok
               end

               Chidori.Relations.current("painters").status != :loading
             end)
    end

    test "Chiezo が取り込み中でも押せる（知らせるだけ）", %{conn: conn} do
      # **ボタンが集めさせていた頃の名残で止めていた。** いまは送るだけなので、
      # 取り込みが走っていても困らない。走っていることは知らせる —— 図がもうすぐ
      # 変わるので、いま読んでいるものが最新でないと分かる
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)
      restart_relations()

      Chidori.HttpStub.stub(fn
        %{url: "http://chiezo.test:7010/v1/ingest/status"} ->
          Chidori.HttpStub.ok(~s({"state":"running","running":true,"source":"chidori_painters"}))

        %{url: url} ->
          if String.contains?(url, "/filter?") do
            Chidori.HttpStub.ok(~s({"results":[],"total":0}))
          else
            Chidori.HttpStub.ok(~s({"collections":[]}))
          end
      end)

      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)

      assert wait_until(fn -> render(live) =~ "いま Chiezo が取り込み中です" end)
      refute live |> element("form[phx-submit=collect] button") |> render() =~ "disabled"
    end

    test "いま何をしているのかを出す", %{conn: conn} do
      # 押してから設定が届くまでに何往復かある。「収集中…」だけだと、
      # 押せていないのと区別が付かない
      restart_relations()
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)
      test_pid = self()

      Chidori.HttpStub.stub(fn
        %{url: "http://chiezo.test:7010/v1/ingest/status"} ->
          Chidori.HttpStub.ok(~s({"running":false}))

        %{method: :post, url: "http://chiezo.test:7010/v1/collect"} ->
          send(test_pid, {:asked, self()})

          receive do
            :go -> Chidori.HttpStub.ok("{}")
          after
            5_000 -> {:error, :timeout}
          end

        %{method: :post} ->
          Chidori.HttpStub.ok("{}")

        %{url: url} ->
          if String.contains?(url, "/filter?") do
            Chidori.HttpStub.ok(~s({"results":[],"total":0}))
          else
            Chidori.HttpStub.ok(~s({"collections":[]}))
          end
      end)

      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "収集の設定を更新" end)

      # ボタンは「送る設定」と同じ枠に入っているので、フォームごと送る
      live |> element("form[phx-submit=collect]") |> render_submit(%{})

      assert_receive {:asked, worker}, 2_000
      assert wait_until(fn -> render(live) =~ "Chiezo に収集を依頼しています" end)

      send(worker, :go)

      assert wait_until(fn ->
               receive do
                 {:asked, pid} -> send(pid, :go)
               after
                 0 -> :ok
               end

               Chidori.Relations.current("painters").status != :loading
             end)
    end

    test "押した合図はサーバーの応答を待たずに出す", %{conn: conn} do
      # 集まるものが無い日は往復が一瞬で終わる。状態の変化だけに任せると、
      # 押したのかどうかが画面に残らない
      # 設定欄は Chiezo から読めたときに出るので、Chiezo を向けておく
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)

      Chidori.HttpStub.stub(fn %{url: url} ->
        if String.contains?(url, "/v1/ai/backends"),
          do: Chidori.HttpStub.ok(~s({"backends":[]})),
          else: Chidori.HttpStub.ok(~s({"collections":[],"results":[],"total":0}))
      end)

      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)

      assert render(live) =~ ~s(phx-disable-with="送っています…")
    end
  end

  describe "代表作" do
    setup do
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)

      docs = [
        %{
          "title" => "クロード・モネ",
          "body" => "説明",
          "tags" => ["画家", "年代:1860-1920", "代表作:印象・日の出"]
        }
      ]

      Chidori.HttpStub.stub(fn
        %{url: url} ->
          if String.contains?(url, "/filter?") do
            Chidori.HttpStub.ok(Jason.encode!(%{"results" => docs, "total" => 1}))
          else
            Chidori.HttpStub.ok(Jason.encode!(%{"collections" => []}))
          end
      end)

      # 図の状態は全体で1つなので、直前のテストの読み直しが終わるのを待ってから頼む
      # （走っている間の依頼は捨てられるので、頼んでもすぐには始まらない）
      assert wait_until(fn -> Chidori.Relations.current("painters").status != :loading end)
      Chidori.Relations.refresh("painters")

      # **読み終えたことは、中身で確かめる。** 前のテストから ready のままなので、
      # 状態だけを見るとすぐ抜けて、読み直しが走っている最中に次のテストへ進む
      assert wait_until(fn ->
               relation = Chidori.Relations.current("painters")

               settled?(relation) and
                 Enum.any?(relation.nodes, &(&1.name == "クロード・モネ" and &1[:works] == ["印象・日の出"]))
             end)

      :ok
    end

    test "1 回目は札と線の先を目立たせるだけで、もう一度押すと詳細が開く", %{conn: conn} do
      # いきなり詳細を開くと、どこと繋がっているかを見る前に図が覆われる
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      html = live |> element(~s|[phx-value-name="クロード・モネ"]|) |> render_click()
      assert html =~ "has-pick"
      assert html =~ "is-picked"
      refute html =~ ~s(role="dialog")

      # 余白を押したら（`relation_map.js` が知らせる）目立たせるのをやめる
      refute render_hook(live, "unpick", %{}) =~ "has-pick"

      assert open_node(live, "クロード・モネ") =~ ~s(role="dialog")
    end

    test "名前を押すと、図に重ねて出す", %{conn: conn} do
      # 図の下に足すと、押した人が画面の外にいることがある
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      html = open_node(live, "クロード・モネ")

      assert html =~ ~s(role="dialog")
      assert html =~ ~s(aria-modal="true")
    end

    test "閉じられる", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      open_node(live, "クロード・モネ")
      html = live |> element(~s|[phx-click="close_work"]|) |> render_click()

      refute html =~ ~s(role="dialog")
    end

    test "図の外を押しても Esc でも閉じられる", %{conn: conn} do
      # 押した先は同じところ。閉じ方を1つしか用意しないと、行き止まりになる
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      open_node(live, "クロード・モネ")
      assert render(live) =~ ~s(phx-click-away="close_work")
      assert render(live) =~ ~s(phx-key="Escape")

      refute render_keydown(live, "close_work", %{"key" => "Escape"}) =~ ~s(role="dialog")
    end
  end

  describe "画家の姿" do
    # 題名はほかのテストと重ねない（引いた結果は 1 日覚えるため）
    setup do
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)

      docs = [
        %{"title" => "肖像のある画家", "body" => "説明", "tags" => ["画家", "年代:1860-1920"]},
        %{"title" => "肖像の無い画家", "body" => "説明", "tags" => ["画家", "年代:1870-1930"]}
      ]

      Chidori.HttpStub.stub(fn %{url: url} ->
        cond do
          String.contains?(url, "/filter?") ->
            Chidori.HttpStub.ok(Jason.encode!(%{"results" => docs, "total" => 2}))

          # 絵は Chiezo に縮めて持たせる（Wikimedia へは出ない）
          String.ends_with?(url, "/v1/thumbs") ->
            Chidori.HttpStub.ok(
              Jason.encode!(%{"thumb" => "/v1/thumbs/" <> String.duplicate("d", 40) <> ".webp"})
            )

          String.contains?(url, "/v1/jawiki/doc") and
              String.contains?(url, URI.encode_www_form("肖像のある画家")) ->
            Chidori.HttpStub.ok(
              Jason.encode!(%{
                "title" => "肖像のある画家",
                "opening" => "画家。",
                "extra" => %{
                  "image" => "https://upload.wikimedia.org/wikipedia/commons/5/54/Self.jpg"
                }
              })
            )

          true ->
            Chidori.HttpStub.ok(Jason.encode!(%{"collections" => []}))
        end
      end)

      assert wait_until(fn -> Chidori.Relations.current("painters").status != :loading end)
      Chidori.Relations.refresh("painters")

      assert wait_until(fn ->
               relation = Chidori.Relations.current("painters")
               settled?(relation) and Enum.any?(relation.nodes, &(&1.name == "肖像のある画家"))
             end)

      :ok
    end

    test "記事に画像があれば、自画像や写真として出す", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      open_node(live, "肖像のある画家")
      html = render_async(live)

      assert html =~ ~s(class="portrait")

      # 見る人のブラウザには Chidori の配り口を指させる（Wikimedia を直に引かせない）
      assert html =~ "/thumbs/" <> String.duplicate("d", 40) <> ".webp"
    end

    test "画像が無ければ何も出さない", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      open_node(live, "肖像の無い画家")
      refute render_async(live) =~ ~s(class="portrait")
    end
  end

  describe "絵の見つからない代表作" do
    # **ほかのテストと題名を重ねない。** 引いた結果は 1 日覚えるので、同じ題名を
    # 絵つきで引いたテストが先に走ると、ここでも絵が見つかってしまう
    @work "記事の無い絵（画像検索のテスト）"

    setup do
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)

      docs = [
        %{
          "title" => "画像検索の画家",
          "body" => "説明",
          "tags" => ["画家", "年代:1860-1920", "代表作:" <> @work]
        }
      ]

      Chidori.HttpStub.stub(fn
        %{url: url} ->
          if String.contains?(url, "/filter?") do
            Chidori.HttpStub.ok(Jason.encode!(%{"results" => docs, "total" => 1}))
          else
            Chidori.HttpStub.ok(Jason.encode!(%{"collections" => []}))
          end
      end)

      assert wait_until(fn -> Chidori.Relations.current("painters").status != :loading end)
      Chidori.Relations.refresh("painters")

      assert wait_until(fn ->
               relation = Chidori.Relations.current("painters")
               settled?(relation) and Enum.any?(relation.nodes, &(&1.name == "画像検索の画家"))
             end)

      :ok
    end

    test "画像検索へつなぐ", %{conn: conn} do
      # 記事を持たない作品のほうが多い。落とすと、代表作が入っているのに何も見られない
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      open_node(live, "画像検索の画家")
      html = render_async(live)

      assert html =~ "Google 画像検索で見る"
      assert html =~ "tbm=isch"
    end
  end

  # **収集の状態は 1 つのプロセスに溜まる。** 押した時刻も覚えているので、
  # 前のテストが押していると次のテストが「少し待ってから」で弾かれる（並びで
  # 結果が変わる）。押すテストは、まっさらな状態から始める
  describe "消えた画家" do
    setup do
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)
      test_pid = self()

      docs = [
        %{"title" => "残っている画家", "body" => "説明", "tags" => ["画家", "年代:1860-1920"]},
        %{
          "title" => "消された画家",
          "body" => "説明",
          "tags" => ["画家", "年代:21世紀", "_chiezo_removed"],
          "extra" => %{"removed_reason" => "区画に入らない", "removed_at" => "2026-09-26T15:19:39+00:00"}
        }
      ]

      Chidori.HttpStub.stub(fn
        %{method: :post, url: url, body: body} ->
          send(test_pid, {:posted, url, Jason.decode!(body)})
          Chidori.HttpStub.ok("{}")

        %{url: "http://chiezo.test:7010/v1/ingest/status"} ->
          Chidori.HttpStub.ok(~s({"running":false}))

        %{url: "http://chiezo.test:7010/v1/ai/backends"} ->
          Chidori.HttpStub.ok(~s({"backends":[]}))

        %{url: url} ->
          if String.contains?(url, "/filter?") do
            Chidori.HttpStub.ok(Jason.encode!(%{"results" => docs, "total" => 2}))
          else
            Chidori.HttpStub.ok(Jason.encode!(%{"collections" => []}))
          end
      end)

      assert wait_until(fn -> Chidori.Relations.current("painters").status != :loading end)
      Chidori.Relations.refresh("painters")

      assert wait_until(fn ->
               relation = Chidori.Relations.current("painters")
               settled?(relation) and Enum.any?(relation[:removed] || [], &(&1.name == "消された画家"))
             end)

      :ok
    end

    test "理由つきで並び、名指しで戻すよう頼める", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)

      html = render(live)
      assert html =~ "消えた画家（1）"
      assert html =~ "区画に入らない"

      live
      |> element(~s|form[phx-submit="restore_painter"]|)
      |> render_submit(%{"name" => "消された画家", "note" => ""})

      assert_receive {:posted, url, body}, 2_000
      assert url =~ "/focus"
      assert body["titles"] == ["消された画家"]
      assert body["note"] =~ "_chiezo_restore"
      assert body["note"] =~ "区画に入らない"
    end
  end

  defp restart_relations do
    :ok = Supervisor.terminate_child(Chidori.Supervisor, Chidori.Relations)
    {:ok, _pid} = Supervisor.restart_child(Chidori.Supervisor, Chidori.Relations)
    :ok
  end

  # 収集の画面で、Chiezo から設定を読み終えるまで待つ。**設定は収集の画面でだけ読む**ので、
  # 巡回の欄や「収集の設定を更新」を触るテストは、まずここを通る
  # 収集の画面（/collect/relations）は設定欄を開いた形で出すので、押さずに待つ
  defp open_settings(live) do
    assert wait_until(fn -> has_element?(live, "form#collect-form") end)
    live
  end

  # 読み直しが走っていないか（走っている間は画面が操作を止める）
  defp settled?(relation), do: relation[:step] in [nil, %{}]

  defp wait_until(check, tries \\ 100) do
    cond do
      check.() -> true
      tries == 0 -> false
      true -> Process.sleep(20) && wait_until(check, tries - 1)
    end
  end

  describe "線の座標" do
    alias ChidoriWeb.RelationsLive

    test "エッジごとに両端の座標を返す" do
      relation = %{
        nodes: [
          %{id: "a", x: 10, y: 20},
          %{id: "b", x: 30, y: 60, label_width: 20, label_height: 10}
        ],
        edges: [%{from: "a", to: "b", kind: :influence, label: "光"}]
      }

      assert [line] = RelationsLive.edge_lines(relation, relation.nodes)
      assert {line.x1, line.y1} == {10, 20}
      assert line.label == "光"

      # 線の上に出す札の位置は**中央どうし**で出す（札が片方へ寄らない）
      assert line.mid_x == 20
    end

    test "矢印の先は、相手の札の枠で止める" do
      # 中央まで引くと、先端が札の下に隠れて「どちらへ向かっているのか」が読めない
      relation = %{
        nodes: [
          %{id: "a", x: 0, y: 0},
          %{id: "b", x: 100, y: 0, label_width: 20, label_height: 10}
        ],
        edges: [%{from: "a", to: "b", kind: :influence, label: nil}]
      }

      assert [line] = RelationsLive.edge_lines(relation, relation.nodes)
      # 真横から来るので、左の辺（中央から幅の半分だけ手前）で止まる
      assert {line.x2, line.y2} == {90.0, 0.0}
    end

    test "斜めから来る線は、近いほうの辺で止める" do
      relation = %{
        nodes: [
          %{id: "a", x: 0, y: 0},
          %{id: "b", x: 100, y: 100, label_width: 20, label_height: 10}
        ],
        edges: [%{from: "a", to: "b", kind: :influence, label: nil}]
      }

      assert [line] = RelationsLive.edge_lines(relation, relation.nodes)
      # 45 度なので上の辺のほうが近い（高さの半分 = 5 だけ手前）
      assert {line.x2, line.y2} == {95.0, 95.0}
    end

    test "図に出ていない相手への線は落とす" do
      relation = %{
        nodes: [%{id: "a", x: 0, y: 0}],
        edges: [%{from: "a", to: "居ない", kind: :related, label: nil}]
      }

      assert RelationsLive.edge_lines(relation, relation.nodes) == []
    end

    test "ノードが増えても線ごとに探し直さない" do
      # かつてはエッジごとに全ノードを線形探索していた（500 人で 25,500 回）。
      # 件数を増やしても現実的な時間で返ることだけ押さえる
      nodes = for i <- 1..2_000, do: %{id: "n#{i}", x: i, y: i}
      edges = for i <- 1..1_999, do: %{from: "n#{i}", to: "n#{i + 1}", kind: :related, label: nil}

      {us, lines} =
        :timer.tc(fn -> RelationsLive.edge_lines(%{nodes: nodes, edges: edges}, nodes) end)

      assert length(lines) == 1_999
      assert div(us, 1000) < 500
    end
  end

  describe "描く数を絞る" do
    alias ChidoriWeb.RelationsLive

    defp node(id, x, y, r), do: %{id: id, x: x, y: y, radius: r, kind: :artist}

    defp graph(nodes), do: %{nodes: nodes, edges: []}

    test "押した札はいちばん上（いちばん後ろ）に描く" do
      # 置く順（drawn_nodes）では押した札が先頭だが、SVG は後に描いたものが上に重なる。
      # 下にあると 2 回目の押し込みが重なった鎖の相手に取られる
      nodes = [node("picked", 0, 0, 10), node("a", 1, 0, 10), node("b", 2, 0, 10)]

      assert Enum.map(
               RelationsLive.paint_order(nodes, %{id: "picked", near: MapSet.new()}),
               & &1.id
             ) ==
               ["a", "b", "picked"]

      # 線を選んでいるとき（id は無い）と何も選んでいないときは、そのまま
      assert RelationsLive.paint_order(nodes, %{id: nil, near: MapSet.new()}) == nodes
      assert RelationsLive.paint_order(nodes, nil) == nodes
    end

    test "探して選んだ札も上に描き、押した札があればそちらをさらに上に" do
      # 線の先の相手は重なっても描くので、下にあると探し当てた作品が相手の裏に隠れた
      nodes = [node("found", 0, 0, 10), node("a", 1, 0, 10), node("b", 2, 0, 10)]

      assert Enum.map(RelationsLive.paint_order(nodes, nil, "found"), & &1.id) == [
               "a",
               "b",
               "found"
             ]

      assert Enum.map(
               RelationsLive.paint_order(nodes, %{id: "a", near: MapSet.new()}, "found"),
               & &1.id
             ) == ["b", "found", "a"]
    end

    test "寄っても札は大きくせず、空いた所に重なっていた札を出す" do
      # 全体表示では重なって隠れる 2 枚も、寄れば札の間が空いて両方出る
      big =
        Map.merge(node("big", 100, 100, 30), %{label_width: 80, label_height: 20, name_size: 14})

      near =
        Map.merge(node("near", 140, 100, 20), %{label_width: 80, label_height: 20, name_size: 14})

      fit = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0, zoom: 1.0}
      zoomed = %{x: 0, y: 0, w: 400, h: 400, ppu: 4.0, zoom: 4.0}

      assert Enum.map(RelationsLive.drawn_nodes(graph([big, near]), fit), & &1.id) == ["big"]

      assert Enum.map(RelationsLive.drawn_nodes(graph([big, near]), zoomed), & &1.id) == [
               "big",
               "near"
             ]

      # 画面の上の大きさは全体表示のまま（4 倍に寄ったら 4 分の 1 に縮めて描く）
      assert RelationsLive.node_scale(big, zoomed) == 0.25
      assert RelationsLive.node_scale(big, fit) == 1.0

      # 名前が読めない大きさの札は、12px の字になるまでは寄るのに合わせて育てる
      tiny = Map.put(big, :name_size, 1.0)
      assert RelationsLive.node_scale(tiny, zoomed) == 1.0
    end

    test "年の目盛りは寄るほど細かく出す" do
      ticks =
        for year <- 2000..2020,
            do: %{year: year, y: (year - 2000) * 10.0, major: rem(year, 25) == 0}

      assert RelationsLive.visible_ticks(ticks, nil) |> Enum.map(& &1.year) == [2000]
      # 引いて見ている（1 年が画面で 5px）ときは 10 年刻みまで
      fit = %{x: 0, y: 0, w: 800, h: 800, ppu: 0.5}
      assert Enum.map(RelationsLive.visible_ticks(ticks, fit), & &1.year) == [2000, 2010, 2020]
      # 1 年が 50px になるまで寄れば、見えている範囲の 1 年ごと
      close = %{x: 0, y: 40, w: 100, h: 30, ppu: 5.0}

      assert Enum.map(RelationsLive.visible_ticks(ticks, close), & &1.year) ==
               Enum.to_list(2004..2007)
    end

    test "見えている範囲の外は描かない" do
      far = node("far", 5_000, 5_000, 30)
      near = node("near", 100, 100, 30)
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      drawn = RelationsLive.drawn_nodes(graph([far, near]), viewport)
      assert Enum.map(drawn, & &1.id) == ["near"]
    end

    test "画面の上で小さすぎるものは描かない" do
      # 全体表示では点にしかならず、DOM を重くするだけで何も伝えない
      big = node("big", 10, 10, 30)
      tiny = node("tiny", 20, 20, 1)
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      drawn = RelationsLive.drawn_nodes(graph([big, tiny]), viewport)
      assert Enum.map(drawn, & &1.id) == ["big"]
    end

    test "夫婦の相手は、小さくても描く" do
      # 線は両端が描かれているときだけ引くので、相手が間引かれると夫婦の線が出なかった
      big = node("big", 10, 10, 30)
      tiny = node("tiny", 200, 200, 1)
      stranger = node("stranger", 300, 300, 1)
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      relation = %{
        graph([big, tiny, stranger])
        | edges: [%{from: "big", to: "tiny", kind: :spouse}]
      }

      drawn = RelationsLive.drawn_nodes(relation, viewport)
      assert Enum.map(drawn, & &1.id) == ["big", "tiny"]
    end

    test "拡大すると小さい丸も出てくる" do
      tiny = node("tiny", 20, 20, 1)
      fit = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}
      zoomed = %{x: 0, y: 0, w: 40, h: 40, ppu: 10.0}

      assert RelationsLive.drawn_nodes(graph([tiny]), fit) == []
      assert [%{id: "tiny"}] = RelationsLive.drawn_nodes(graph([tiny]), zoomed)
    end

    test "多すぎるときは大きい順に頭打ちにする" do
      # 図がどれだけ大きくても、描く数が一定に収まる
      nodes = for i <- 1..3_000, do: node("n#{i}", 10, 10, rem(i, 40) + 10)
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      drawn = RelationsLive.drawn_nodes(graph(nodes), viewport)

      assert length(drawn) < length(nodes)
      # 残ったものは大きい順
      radii = Enum.map(drawn, & &1.radius)
      assert radii == Enum.sort(radii, :desc)
    end

    test "大きさが同じなら、閲覧数の多い札が場所を取る" do
      # 上位の札は大きさが上限で揃うので、並び順で決めると 1 位が 10 位に場所を取られた
      tenth = Map.put(node("tenth", 100, 100, 30), :views, 20_000)
      first = Map.put(node("first", 102, 102, 30), :views, 900_000)
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      drawn = RelationsLive.drawn_nodes(graph([tenth, first]), viewport)
      assert Enum.map(drawn, & &1.id) == ["first"]
    end

    test "範囲がまだ分からなければ、大きいものだけを描く" do
      # 画面が繋がる前の 1 回目。全部並べると、そこでもう固まる
      big = node("big", 10, 10, 30)
      tiny = node("tiny", 20, 20, 1)

      drawn = RelationsLive.drawn_nodes(graph([big, tiny]), nil)
      assert Enum.map(drawn, & &1.id) == ["big"]
    end

    test "選んだ札は小さくても、大きい相手と重なっても描く" do
      # 相手の大きい札に場所を取られて、選んだ札だけが消えていた
      big = node("big", 100, 100, 30)
      tiny = node("tiny", 102, 102, 1)
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}
      relation = %{graph([big, tiny]) | edges: [%{from: "big", to: "tiny", kind: :costar}]}

      drawn =
        RelationsLive.drawn_nodes(relation, viewport, %{
          id: "tiny",
          near: MapSet.new(["tiny", "big"])
        })

      assert Enum.sort(Enum.map(drawn, & &1.id)) == ["big", "tiny"]
    end

    test "選んだ札の鎖の先（同じ主演の 2 つ先の作品）は、小さくても描く" do
      # 鎖の先が間引かれると、そこへの線も引けず、鎖が 1 本目で途切れて見えた
      a = node("a", 50, 50, 30)
      b = node("b", 150, 150, 30)
      c = node("c", 250, 250, 1)
      stranger = node("stranger", 300, 300, 1)
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      relation = %{
        graph([a, b, c, stranger])
        | edges: [
            %{from: "a", to: "b", kind: :costar, label: "甲", via: "主演", value: "甲"},
            %{from: "b", to: "c", kind: :costar, label: "甲", via: "主演", value: "甲"}
          ]
      }

      pick =
        RelationsLive.pick_of(
          %{relation | nodes: Enum.map(relation.nodes, &Map.put(&1, :name, &1.id))},
          "a"
        )

      drawn = RelationsLive.drawn_nodes(relation, viewport, pick)
      assert Enum.sort(Enum.map(drawn, & &1.id)) == ["a", "b", "c"]
      assert length(RelationsLive.edge_lines(relation, drawn)) == 2
    end

    test "描かれていない相手への線は引かない" do
      # 片方しか出ていない線は、どこへ向かうのか読めないまま画面の外へ消える
      a = node("a", 10, 10, 30)
      b = node("b", 20, 20, 30)
      relation = %{nodes: [a, b], edges: [%{from: "a", to: "b", kind: :related, label: nil}]}

      assert RelationsLive.edge_lines(relation, [a]) == []
      assert [_line] = RelationsLive.edge_lines(relation, [a, b])
    end
  end

  describe "巡回ごとに相手を選ぶ" do
    defp painters_collection_json do
      item = %{
        "name" => "chidori_painters",
        "enabled" => true,
        "prompt" => "x",
        "cursor" => "",
        "extract" => %{"source" => "jawiki", "tag" => "画家"},
        "sweeps" => [
          %{
            "name" => "ざっと見る",
            "interval_minutes" => 360,
            "enabled" => true,
            "backend" => "claude"
          },
          %{
            "name" => "整理",
            "interval_minutes" => 1440,
            "enabled" => true,
            "worker" => "精査"
          },
          %{"name" => "割り込み", "on_demand" => true, "enabled" => true}
        ]
      }

      {Jason.encode!(%{"collections" => [item]}), Jason.encode!(item)}
    end

    defp stub_chiezo(test_pid) do
      {collections, one} = painters_collection_json()

      Chidori.HttpStub.stub(fn
        %{url: "http://chiezo.test:7010/v1/ai/backends"} ->
          Chidori.HttpStub.ok(
            ~s({"backends":[) <>
              ~s({"id":"codex","label":"Codex","kind":"backend","models":["gpt-a","gpt-b"]},) <>
              ~s({"id":"claude","label":"Claude","kind":"backend","models":["opus"]},) <>
              ~s({"id":"worker:精査","label":"精査","kind":"worker","models":[]}) <>
              ~s(]})
          )

        %{url: "http://chiezo.test:7010/v1/ingest/status"} ->
          Chidori.HttpStub.ok(~s({"running":false}))

        %{method: :patch, body: body} ->
          send(test_pid, {:patched, body})
          Chidori.HttpStub.ok("{}")

        %{method: :post} ->
          Chidori.HttpStub.ok("{}")

        %{url: url} ->
          cond do
            String.contains?(url, "/filter?") -> Chidori.HttpStub.ok(~s({"results":[],"total":0}))
            String.ends_with?(url, "/v1/collect") -> Chidori.HttpStub.ok(collections)
            true -> Chidori.HttpStub.ok(one)
          end
      end)
    end

    setup do
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)
      stub_chiezo(self())
      restart_relations()
    end

    test "ワーカーを選ぶと、その値のまま Chiezo へ送られる", %{conn: conn} do
      # 相手の欄に入ったまま送れば、Chiezo が `worker` へ振り分ける ——
      # こちら側が振り分けると、どこに入れるかを知っているのが 2 か所になる
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|ざっと見る|backend" => "worker:精査"})

      live |> element("form#collect-form") |> render_submit(%{})

      assert_receive {:patched, body}, 5_000
      rough = Enum.find(Jason.decode!(body)["sweeps"], &(&1["name"] == "ざっと見る"))

      assert rough["backend"] == "worker:精査"
    end

    test "ワーカーに頼む回は、そのワーカーが選ばれた状態で出る", %{conn: conn} do
      # Chiezo は別の項目（`worker`）で返すので、相手の欄と比べても一致しない ——
      # こちらで相手の欄の値へ直さないと、何も選ばれていないように見える
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      html = live |> element("form#collect-form table") |> render()

      assert html =~ ~s(<option value="worker:精査" selected=)
    end

    test "ワーカーも相手の選択肢に並ぶ", %{conn: conn} do
      # **一覧に無いものは選ばせようがない。** Chiezo は相手とワーカーを同じ一覧で
      # 返すので、こちらは種類で見出しを分けて並べるだけ
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      html = live |> element("form#collect-form table") |> render()

      assert html =~ ~s(<optgroup)
      assert html =~ ~s(<option value="worker:精査")
    end

    test "ワーカーを選ぶと、モデルの欄は出ない", %{conn: conn} do
      # 渡す先はそのときの枠で決まるので、モデルを 1 つ選んでも
      # どの相手に対する指定なのかが決まらない
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|ざっと見る|backend" => "worker:精査"})

      html = live |> element("form#collect-form table") |> render()

      refute html =~ ~s(name="sweep|ざっと見る|model")
    end

    test "考える量の欄は持たない", %{conn: conn} do
      # モデルの名前に畳んであるので、残すと選べるのに効かない欄になる
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      html = live |> element("form#collect-form table") |> render()

      refute html =~ "effort"
    end

    test "選んだ相手が、図が届いても元に戻らない", %{conn: conn} do
      # **これが「選んだのに反映されない」の正体だった。** フォームの中身を
      # サーバーが覚えていないと、図や状態が届いた拍子に描き直されて、
      # 選んだところが Chiezo に入っている値へ戻る（選んだつもりで押すと、
      # いま入っている値がそのまま送り返される）
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|ざっと見る|backend" => "codex", "sweep|ざっと見る|model" => "gpt-b"})

      # 図が届いたことにして描き直す（実際には読み直しが終わったとき）
      send(live.pid, {:relation_updated, Chidori.Relations.current("painters")})
      html = live |> element("form#collect-form table") |> render()

      assert html =~ ~s(<option value="codex" selected=)
      assert html =~ ~s(<option value="gpt-b" selected=)
    end

    test "走らない理由は Chiezo が言う" do
      # **予定を持っていないことと、走らないことは違う。** どちらも予定が空なので、
      # 区別せずに出すと「いますぐ」と書いてある回を何日も待ち続けることになる
      rows =
        ChidoriWeb.Collect.sweep_rows(%{
          collection: %{
            enabled: true,
            partitions_total: 10,
            sweeps: [
              %{
                name: "整理",
                backend: nil,
                model: nil,
                effort: nil,
                interval_minutes: 360,
                cover_days: nil,
                on_demand: false,
                use_extract: false,
                use_feed: false,
                enabled: true,
                blocked: "「ざっと見る」の一周待ち",
                next_run_at: nil,
                last_run_at: nil,
                last_status: nil,
                last_error: nil,
                partitions_visited: 0
              }
            ]
          }
        })

      assert [%{next: "「ざっと見る」の一周待ち"}] = rows
    end

    test "時計を持たない巡回にも相手を選べる", %{conn: conn} do
      # 画家のモーダルから頼む「詳しく調べて」は割り込みとして走る。**人が待っている
      # 場面**なので、定時の巡回と同じ相手を使う理由が無い
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "整理" end)

      html = live |> element("form#collect-form table") |> render()
      assert html =~ "時計なし"
      assert html =~ "頼まれたとき"
      assert html =~ ~s(name="sweep|割り込み|backend")
    end

    test "モデルも巡回ごとに選べる", %{conn: conn} do
      # **相手だけ選べても足りない。** 同じ相手でもモデルで結果も時間も変わるので、
      # 巡回ごとに選べないと「じっくりだけ重いモデルで」が表せない
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "整理" end)

      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|整理|backend" => "codex", "sweep|整理|model" => "gpt-b"})

      # 候補は選び直した相手のもの（別の相手のモデルは並ばない）
      html = live |> element(~s(select[name="sweep|整理|model"])) |> render()
      assert html =~ "gpt-a"
      assert html =~ "gpt-b"
      refute html =~ "opus"

      live |> element("form#collect-form") |> render_submit(%{})

      assert_receive {:patched, body}, 5_000
      sweep = Enum.find(Jason.decode!(body)["sweeps"], &(&1["name"] == "整理"))
      assert sweep["model"] == "gpt-b"
    end

    test "選べるものが無い欄は出さない", %{conn: conn} do
      # **「既定」しか入っていないセレクトは、押せるのに何も選べない。**
      # 考える量を持たない相手と、モデルの名前に考える量が埋まっている相手
      # （Antigravity）がここに当たる —— Chiezo 側が空の一覧で知らせてくる
      Chidori.HttpStub.stub(fn
        %{url: "http://chiezo.test:7010/v1/ai/backends"} ->
          Chidori.HttpStub.ok(
            ~s({"backends":[{"id":"antigravity","label":"Antigravity","models":["gemini-3.8-flash-high"],"efforts":[]}]})
          )

        %{url: url} ->
          cond do
            String.contains?(url, "/v1/collect/") ->
              Chidori.HttpStub.ok(elem(painters_collection_json(), 1))

            String.contains?(url, "/v1/collect") ->
              Chidori.HttpStub.ok(elem(painters_collection_json(), 0))

            true ->
              Chidori.HttpStub.ok(~s({"results":[],"total":0}))
          end
      end)

      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|ざっと見る|backend" => "antigravity"})

      html = live |> element("form#collect-form table") |> render()
      assert html =~ ~s(name="sweep|ざっと見る|model")
      refute html =~ ~s(name="sweep|ざっと見る|effort")
    end

    test "選び直した欄が、前に覚えた値に上書きされない", %{conn: conn} do
      # **一度覚えた欄を二度と変えられなくなっていた。** 相手を選んだ拍子に
      # 「モデル: 空」まで覚え、そのあとモデルを選んでも空のまま送られる ——
      # 画面では選べているように見えるので、押すまで気づけない
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "割り込み" end)

      # まず相手を選ぶ（このときモデルは空のまま送られてくる）
      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|整理|backend" => "codex", "sweep|整理|model" => ""})

      # 次にモデルを選ぶ
      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|整理|backend" => "codex", "sweep|整理|model" => "gpt-5.6-sol-high"})

      live |> element("form#collect-form") |> render_submit(%{})

      assert_receive {:patched, body}, 5_000
      sweep = Enum.find(Jason.decode!(body)["sweeps"], &(&1["name"] == "整理"))
      assert sweep["model"] == "gpt-5.6-sol-high"
    end

    test "読み直している最中に押しても、設定は送られる", %{conn: conn} do
      # **押下が黙って捨てられていた。** 8,000 件の読み直しは数十秒かかり、そのあいだ
      # ボタンは押せるのに何も起きない —— 画面には何も出ないので、設定が送られて
      # いないことに気づきようがなかった
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      # 溜まったものの読み出しだけを止めて、読み直しが終わらない状態を作る
      {collections, one} = painters_collection_json()
      test_pid = self()

      Chidori.HttpStub.stub(fn
        %{method: :patch, body: body} ->
          send(test_pid, {:patched, body})
          Chidori.HttpStub.ok("{}")

        %{method: :post} ->
          Chidori.HttpStub.ok("{}")

        %{url: url} ->
          cond do
            # 収集の状態に添える件数（消したもの・まだ目を通していないもの）は 1 件だけ読む。
            # 止めるのは溜まったものの読み出しだけ
            String.contains?(url, "/filter?") and String.contains?(url, "limit=1&") ->
              Chidori.HttpStub.ok(~s({"results":[],"total":0}))

            String.contains?(url, "/filter?") ->
              send(test_pid, {:reading, self()})

              receive do
                :go -> Chidori.HttpStub.ok(~s({"results":[],"total":0}))
              after
                5_000 -> {:error, :timeout}
              end

            String.ends_with?(url, "/v1/collect") ->
              Chidori.HttpStub.ok(collections)

            String.contains?(url, "/v1/ingest/status") ->
              Chidori.HttpStub.ok(~s({"running":false}))

            true ->
              Chidori.HttpStub.ok(one)
          end
      end)

      Chidori.Relations.refresh("painters")
      assert_receive {:reading, reader}, 2_000
      assert Chidori.Relations.current("painters").status == :loading

      live
      |> element("form#collect-form")
      |> render_change(%{"sweep|ざっと見る|backend" => "codex"})

      live |> element("form#collect-form") |> render_submit(%{})

      assert_receive {:patched, body}, 5_000
      sweep = Enum.find(Jason.decode!(body)["sweeps"], &(&1["name"] == "ざっと見る"))
      assert sweep["backend"] == "codex"

      # 止めたままにすると、次のテストへ :loading のまま持ち越す
      send(reader, :go)

      assert wait_until(fn ->
               receive do
                 {:reading, pid} -> send(pid, :go)
               after
                 0 -> :ok
               end

               Chidori.Relations.current("painters").status != :loading
             end)
    end

    test "選んだものが Chiezo へ送られる", %{conn: conn} do
      # **空文字も送る。** あれは「Chiezo の既定にまかせる」を選んだという意思表示で、
      # 落とすと一度決めた相手を画面から外せない
      {:ok, live, _html} = live(conn, ~p"/collect/relations?view=painters")
      open_settings(live)
      assert wait_until(fn -> render(live) =~ "ざっと見る" end)

      live
      |> element("form#collect-form")
      |> render_change(%{
        "sweep|ざっと見る|backend" => "codex",
        "sweep|ざっと見る|model" => "gpt-b",
        "sweep|整理|backend" => ""
      })

      live |> element("form#collect-form") |> render_submit(%{})

      assert_receive {:patched, body}, 5_000
      sweeps = Jason.decode!(body)["sweeps"]
      rough = Enum.find(sweeps, &(&1["name"] == "ざっと見る"))
      deep = Enum.find(sweeps, &(&1["name"] == "整理"))

      assert rough["backend"] == "codex"
      assert rough["model"] == "gpt-b"
      assert deep["backend"] == ""
    end
  end

  describe "未レビューの区画を先にざっと見てもらう" do
    alias ChidoriWeb.RelationsLive

    test "区画ごとの未レビューの人数を、Chiezo と同じ規則で数える" do
      collection = %{partitions: [%{key: "日本|-", count: 25}, %{key: "フランス|-", count: 20}]}

      nodes = [
        %{name: "あ", tags: ["地域:日本", "年代:1900-1950"], unreviewed?: true},
        %{name: "い", tags: ["地域:日本", "年代:1910-1960"], unreviewed?: true},
        %{name: "う", tags: ["地域:日本", "年代:1920-1970"], unreviewed?: false},
        %{name: "え", tags: ["地域:フランス", "年代:1800-1850"], unreviewed?: true}
      ]

      counts = Chidori.Relations.unreviewed_by_partition(collection, nodes)
      assert counts == %{"日本|-" => 2, "フランス|-" => 1}

      assert RelationsLive.unreviewed_in(%{partition_unreviewed: counts}, "日本|-") == 2
      assert RelationsLive.unreviewed_in(%{partition_unreviewed: counts}, "無い区画") == 0
    end

    test "画家の区画は、押したときに割り出して頼む" do
      test_pid = self()

      collection = %{
        "name" => "chidori_painters",
        "partitions" => [%{"key" => "日本|-", "count" => 3}]
      }

      Chidori.HttpStub.stub(fn
        %{method: :post, url: url, body: body} ->
          send(test_pid, {:focus, url, Jason.decode!(body)})
          Chidori.HttpStub.ok("{}")

        %{url: url} ->
          if String.ends_with?(url, "/v1/collect"),
            do: Chidori.HttpStub.ok(Jason.encode!(%{"collections" => [collection]})),
            else: Chidori.HttpStub.ok(Jason.encode!(collection))
      end)

      assert {:ok, "日本|-"} =
               Chidori.Relations.ask_painter_partition("http://chiezo.test", "誰か", [
                 "地域:日本",
                 "年代:1900-1950"
               ])

      assert_received {:focus, _url, body}
      assert body["sweep"] == "ざっと見る"
      assert body["partition"] == "日本|-"
      assert body["note"] =~ ~r/^日本\|- の区画を先にざっと見て/
    end

    test "ざっと見るの指示文は、区画の名前で始める" do
      note = RelationsLive.partition_note("日本|-", "", Chidori.Relations.rough_sweep())
      assert note =~ ~r/^日本\|- の区画を先にざっと見て/
    end

    test "ざっと見るの巡回として、区画を名指しして頼む" do
      test_pid = self()

      Chidori.HttpStub.stub(fn %{method: :post, url: url, body: body} ->
        send(test_pid, {:focus, url, Jason.decode!(body)})
        Chidori.HttpStub.ok("{}")
      end)

      assert :ok = Chidori.Relations.ask_partition("http://chiezo.test", "日本|-", "先に", "ざっと見る")
      assert_received {:focus, url, body}
      assert url =~ "/focus"
      assert body["sweep"] == "ざっと見る"
      assert body["partition"] == "日本|-"
    end
  end

  describe "設定欄" do
    setup do
      System.put_env("CHIEZO_BASE_URL", "http://chiezo.test:7010")
      on_exit(fn -> System.delete_env("CHIEZO_BASE_URL") end)
      :ok
    end

    test "図を見る画面では Chiezo から設定を読まず、収集の画面では読み終えるまで設定を出さない", %{conn: conn} do
      test_pid = self()

      Chidori.HttpStub.stub(fn %{url: url} ->
        cond do
          # 最近の回は設定とは別に読む（待たせない）
          String.contains?(url, "/v1/collect/changes") ->
            Chidori.HttpStub.ok(~s({"changes":[]}))

          String.contains?(url, "/v1/collect") or String.contains?(url, "/v1/ai/backends") ->
            # 読みに来たことを知らせて、テストが許すまで待つ
            send(test_pid, {:settings_asked, self()})

            receive do
              :go -> Chidori.HttpStub.ok(~s({"collections":[],"backends":[]}))
            after
              5_000 -> {:error, :timeout}
            end

          # **図は読めるようにしておく。** 空だと、理由を切り分けるために図の側が
          # 収集の設定を読みに来る（それは設定欄とは別の、正しい動き）
          true ->
            Chidori.HttpStub.ok(
              Jason.encode!(%{
                "results" => [%{"title" => "設定欄の画家", "tags" => ["画家"], "body" => "説明"}],
                "total" => 1
              })
            )
        end
      end)

      assert wait_until(fn -> Chidori.Relations.current("painters").status != :loading end)
      Chidori.Relations.refresh("painters")

      assert wait_until(fn ->
               relation = Chidori.Relations.current("painters")
               settled?(relation) and Enum.any?(relation.nodes, &(&1.name == "設定欄の画家"))
             end)

      flush()
      {:ok, _live, html} = live(conn, ~p"/relations?view=painters")

      # 図を見る画面では読まない（設定欄そのものを出さない）
      refute html =~ "collect-form"
      refute html =~ ~s(id="settings-toggle")
      refute_receive {:settings_asked, _pid}, 300

      # 収集の画面は開いた形で出し、そのときに読む
      {:ok, live, html} = live(conn, ~p"/collect/relations?view=painters")
      assert html =~ "Chiezo から情報を取得しています"
      refute html =~ "collect-form"

      # 読み終えたら設定が出る（2 つの問い合わせの両方を通す）
      for _ <- 1..2 do
        assert_receive {:settings_asked, pid}, 2_000
        send(pid, :go)
      end

      assert wait_until(fn -> has_element?(live, "form#collect-form") end)
      refute render(live) =~ "Chiezo から情報を取得しています"
    end
  end

  describe "画家の区画の一覧" do
    test "ざっと見ると整理の印を巡回ごとに持つ" do
      # 1 本の巡回の印だけを出すと、まだ回っていないほうの「まだ」が全区画に並ぶ
      state = %{
        collection: %{
          partitions: [
            %{key: "日本|-", count: 3, visits: %{"ざっと見る" => "2026-09-20T00:00:00+00:00"}},
            %{key: "フランス|-", count: 2, visits: %{}}
          ]
        }
      }

      [first, second] = ChidoriWeb.Collect.partition_rows(state, ["ざっと見る", "整理"])

      # まだ見ていないものが先
      assert first.key == "フランス|-"
      assert first.seen_at == %{}
      assert second.seen_at["ざっと見る"] =~ "2026-09-20"
      refute Map.has_key?(second.seen_at, "整理")
    end
  end

  describe "未レビューの数がいつのものか" do
    test "図を取得した時刻を出す（見た印より古いことがあるため）" do
      at = ~U[2026-09-25 00:53:00Z]
      assert ChidoriWeb.RelationsLive.unreviewed_as_of(%{checked_at: at}) =~ "2026-09-25 09:53"
      assert ChidoriWeb.RelationsLive.unreviewed_as_of(%{}) == "まだ取得していません"
    end
  end

  describe "設定欄の頭" do
    alias ChidoriWeb.RelationsLive

    test "読めているときは状態の一文を出さず、読めなかったときだけ理由を出す" do
      assert RelationsLive.trouble_message(%{status: :ready, reason: nil}) == nil

      assert RelationsLive.trouble_message(%{status: :stale, reason: :chiezo_unavailable}) =~
               "接続できません"
    end

    test "出どころは Chiezo で育てる図に出す（収集の名前つき）" do
      assert RelationsLive.origin_note("painters") =~ "Chiezo に溜まった内容から作っています"
      assert RelationsLive.origin_note("people") =~ "chidori_people"
    end
  end

  describe "この画家を詳しく調べてもらう" do
    alias ChidoriWeb.RelationsLive

    test "断られたら、その理由を出す" do
      # **黙って捨てない。** 取り込みが走っている間の割り込みは Chiezo が受け付けない
      # ので、捨てると「頼んだのに何も起きない」だけが残る（実際にそうなった）
      relation = %{focus: %{painter: "モネ", state: :failed, reason: :chiezo_busy}}
      asked = RelationsLive.focus_state(relation, "モネ")

      assert asked.state == :failed
      assert RelationsLive.focus_error(asked) =~ "取り込み中"
    end

    test "別の画家のぶんは出さない" do
      relation = %{focus: %{painter: "モネ", state: :failed, reason: :chiezo_busy}}
      assert RelationsLive.focus_state(relation, "ゴッホ") == nil
    end

    test "まだ何も頼んでいなければ何も出さない" do
      assert RelationsLive.focus_state(%{}, "モネ") == nil
      assert RelationsLive.focus_error(%{painter: "モネ", state: :sent}) == nil
    end
  end

  describe "動いたものだけ" do
    alias Chidori.Relations.Graph
    alias ChidoriWeb.RelationsLive

    defp painters(stamps) do
      for {name, stamp} <- stamps do
        %{
          "title" => name,
          "body" => "説明",
          "tags" => ["画家", "年代:1800-1900"],
          "updated_at" => stamp
        }
      end
    end

    test "動いた件数と時刻を一言で出す" do
      graph =
        Graph.from_docs(
          painters([
            {"モネ", "2026-09-11T15:59:11+00:00"},
            {"ダ・ヴィンチ", "2026-09-01T00:00:00+00:00"}
          ])
        )

      note = RelationsLive.changed_note(graph)
      assert note =~ "1 件"
      # 時刻は日本時間で出す（+09:00）
      assert note =~ "2026-09-12 00:59 JST"
    end

    test "動いたものが無ければ何も言わない" do
      # 最初の一括作成。**比べる先が無い**ので、件数を出しても読む人には何も言えていない
      graph = Graph.from_docs(painters([{"モネ", "2026-09-01T00:00:00+00:00"}]))
      assert RelationsLive.changed_note(graph) == nil
    end

    test "押している間は、動いたものだけで置き直した図を描く" do
      graph =
        Graph.from_docs(
          painters([
            {"モネ", "2026-09-11T15:59:11+00:00"},
            {"ダ・ヴィンチ", "2026-09-01T00:00:00+00:00"}
          ])
        )

      all = RelationsLive.shown(graph, %{changed_only: false, style_filter: nil})
      only = RelationsLive.shown(graph, %{changed_only: true, style_filter: nil})

      assert length(all.nodes) == 2
      assert Enum.map(only.nodes, & &1.name) == ["モネ"]
    end
  end

  describe "探して寄る" do
    alias ChidoriWeb.RelationsLive

    test "選んだ人と繋がっている相手は、小さくても描く" do
      # 周りの関連図を読むために寄っているので、小さいという理由で消えては用をなさない
      focus = %{id: "a", x: 10, y: 10, radius: 1, kind: :artist}
      neighbour = %{id: "b", x: 20, y: 20, radius: 1, kind: :artist}
      other = %{id: "c", x: 30, y: 30, radius: 1, kind: :artist}

      relation = %{
        nodes: [focus, neighbour, other],
        edges: [%{from: "a", to: "b", kind: :related, label: nil}]
      }

      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      # 焦点が無ければ、小さすぎて 1 つも描かれない
      assert RelationsLive.drawn_nodes(relation, viewport) == []

      drawn = RelationsLive.drawn_nodes(relation, viewport, "a") |> Enum.map(& &1.id)
      assert "a" in drawn
      assert "b" in drawn
      refute "c" in drawn
    end

    test "繋がりの無い人を選んでも、その人だけは描く" do
      focus = %{id: "a", x: 10, y: 10, radius: 1, kind: :artist}
      relation = %{nodes: [focus], edges: []}
      viewport = %{x: 0, y: 0, w: 400, h: 400, ppu: 1.0}

      assert [%{id: "a"}] = RelationsLive.drawn_nodes(relation, viewport, "a")
    end

    test "名前に含まれるかで探し、知られている順に返す", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      html = live |> form(".relation-search", %{q: "ゴッホ"}) |> render_change()
      assert html =~ "ゴッホ"
    end

    test "空のまま欄に入ると候補を出し、欄の外を押すか Esc で閉じる", %{conn: conn} do
      {:ok, live, html} = live(conn, ~p"/relations?view=painters")
      refute html =~ "relation-matches"

      input = element(live, ".relation-search input")
      ranked? = Enum.any?(Chidori.Relations.current("painters").nodes, &((&1[:views] || 0) > 0))
      assert render_focus(input, %{"value" => ""}) =~ "relation-matches" == ranked?

      assert render_focus(input, %{"value" => "ゴッホ"}) =~ "relation-matches"
      refute render_keydown(input, %{"key" => "Escape"}) =~ "relation-matches"
    end

    test "選んだ人へ寄るときは、いま描いている図の上の位置を渡す（倍率は画面の側で変えない）", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")
      node = hd(Chidori.Relations.current("painters").nodes)

      render_hook(live, "focus", %{"name" => node.name})

      assert_push_event(live, "focus", %{x: x, y: y, r: r})
      assert {x, y} == {node.x, node.y}
      assert r == RelationsLive.radius_of(node)
    end

    test "探して選んだ札から波紋を広げる。別の札を押している間は出さず、前に押した札は忘れる", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")
      [one, other | _] = Chidori.Relations.current("painters").nodes
      # 読み込み前の見本の図は描かないので、読めた図として届ける
      relation = Map.put(Chidori.Relations.current("painters"), :sample?, false)
      send(live.pid, {:relation_updated, relation})
      refute has_element?(live, "[data-focus-ripple]")

      render_hook(live, "show_node", %{"name" => other.name})
      assert has_element?(live, ".relation-canvas.has-pick")

      render_hook(live, "focus", %{"name" => one.name})
      assert has_element?(live, "[data-focus-ripple] rect")
      refute has_element?(live, ".relation-canvas.has-pick")

      render_hook(live, "show_node", %{"name" => other.name})
      refute has_element?(live, "[data-focus-ripple]")

      render_hook(live, "unpick", %{})
      assert has_element?(live, "[data-focus-ripple]")

      render_hook(live, "clear_search", %{})
      refute has_element?(live, "[data-focus-ripple]")
    end

    test "名指しで開いた名前の札が無ければ、名前で探した形にする（主演の詳細の「芸能人の図で探す」）", %{
      conn: conn
    } do
      {:ok, live, _html} = live(conn, ~p"/relations?#{%{"view" => "people", "focus" => "三船"}}")

      graph =
        Chidori.Relations.Graph.from_docs(
          [%{"title" => "三船敏郎", "tags" => ~w(芸能人 種別:俳優 年代:1920-1997)}],
          Chidori.Relations.People.graph_spec()
        )

      relation =
        Chidori.Relations.current("people")
        |> Map.merge(graph)
        |> Map.put(:checked_at, DateTime.utc_now())

      send(live.pid, {:relation_updated, relation})
      render(live)
      assigns = :sys.get_state(live.pid).socket.assigns

      assert assigns.query == "三船"
      assert [_ | _] = assigns.matches
    end

    test "空の検索では候補を出さない", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      html = live |> form(".relation-search", %{q: ""}) |> render_change()
      refute html =~ "relation-matches"
    end

    test "検索をやめると焦点も外れる", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      live |> form(".relation-search", %{q: "ゴッホ"}) |> render_change()
      html = live |> element(~s|button[phx-click="clear_search"]|) |> render_click()

      refute html =~ "relation-matches"
    end
  end

  describe "区画の一覧" do
    # 区画の並べ方はどの収集でも同じなので、共有の側にある
    alias ChidoriWeb.Collect
    alias ChidoriWeb.RelationsLive

    test "まだ見ていない区画が先に並ぶ" do
      # 並びがそのまま「次に回ってくる順」になる
      relation = %{
        collection: %{
          partitions: [
            %{key: "日本|1900-1910", count: 25, visits: %{"整理" => "2026-09-01T00:00:00Z"}},
            %{key: "フランス|1840-1869", count: 24, visits: %{}},
            %{key: "イタリア|1500-1600", count: 20, visits: %{"整理" => "2026-08-01T00:00:00Z"}}
          ]
        }
      }

      assert Enum.map(Collect.partition_rows(relation, "整理"), & &1.key) ==
               ["フランス|1840-1869", "イタリア|1500-1600", "日本|1900-1910"]
    end

    test "区画を持たない図では空" do
      assert Collect.partition_rows(%{collection: nil}, "整理") == []
    end

    test "頼みごとは必ず区画の名前で始まる" do
      # 指示文だけを読んだ人には、どこ宛てか分からない
      assert RelationsLive.partition_note("日本|1900-1910", nil) =~ "日本|1900-1910"
      assert RelationsLive.partition_note("日本|1900-1910", "年代を埋めて") =~ "年代を埋めて"
    end

    test "取り直している最中は、取得中だと分かる" do
      # 読んでいるあいだは `status` が :loading。途中経過（`step`）だけを見ていた頃は、
      # 取得中もボタンが押せるままだった
      assert RelationsLive.reloading?(%{status: :loading, step: nil})
      assert RelationsLive.reloading?(%{status: :ready, step: :collecting})
      refute RelationsLive.reloading?(%{status: :ready, step: nil})
      refute RelationsLive.reloading?(%{status: :ready, step: %{}})
    end

    test "整理の既定の頼みごとは、いつもの手順を全部書く" do
      # 割り込みは「次の指示にだけ従って」と前置きされる。「調べて」だけだと、
      # 消したものの見直しに手を付けない
      note = RelationsLive.partition_note("日本|1900-1910", "")
      assert note =~ ~r/^日本\|1900-1910 の区画を/
      assert note =~ "消し間違いが無いか見直す"
    end

    test "消えた画家を戻す頼みごとは、名前・理由・戻す印を書く" do
      note = RelationsLive.restore_note("消えた人", "範囲に入らない", "")
      assert note =~ ~r/^消えた人について。/
      assert note =~ "「範囲に入らない」という理由で"
      assert note =~ "_chiezo_restore"
      assert RelationsLive.restore_note("消えた人", "", "年代は 1980 頃") =~ "補足: 年代は 1980 頃"
    end
  end

  describe "見た記録" do
    alias Chidori.Relations.Mark
    alias Chidori.Relations.Marks

    test "書いた印が、次に開いたときにも出ている", %{conn: conn} do
      {:ok, _} =
        Marks.put("painters", "クロード・モネ", %{
          "seen" => true,
          "seen_on" => "2026-09-12",
          "note" => "回顧展で見た"
        })

      # **図はまだ Chiezo から読めていなくても、印だけは読めている必要がある** ——
      # 印は Chidori が持っているもので、向こうの都合で消えてはいけない
      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")

      assert %Mark{note: "回顧展で見た"} = :sys.get_state(live.pid).socket.assigns.marks["クロード・モネ"]
    end

    test "見た日の既定は日本時間の今日", %{conn: _conn} do
      # UTC で動くコンテナでは、日本の朝 9 時までが前日になる
      assert RelationsLive.seen_on_value(%Mark{}) == Date.to_iso8601(Chidori.Jst.today())
      assert RelationsLive.seen_on_value(%Mark{seen_on: ~D[2026-01-02]}) == "2026-01-02"
    end

    test "見た印の付いたものが、行き先の一覧に並ぶ" do
      relation = %{
        nodes: [%{name: "クロード・モネ"}, %{name: "エドガー・ドガ"}, %{name: "誰も見ていない人"}]
      }

      marks = %{
        "クロード・モネ" => %Mark{seen: true, seen_on: ~D[2026-09-01]},
        "エドガー・ドガ" => %Mark{seen: true, seen_on: ~D[2026-09-10]},
        # 図に出ていないものは並べない（選んでも動かない行き先になる）
        "図にいない人" => %Mark{seen: true}
      }

      assert RelationsLive.seen_options(relation, marks) == [
               {"エドガー・ドガ", "エドガー・ドガ（2026-09-10）"},
               {"クロード・モネ", "クロード・モネ（2026-09-01）"}
             ]
    end

    test "見た印だけが図の「見た」の札になり、凡例に数が出る" do
      nodes = [%{name: "見た作品"}, %{name: "メモだけ"}, %{name: "印なし"}]

      marks = %{
        "見た作品" => %Mark{seen: true, seen_on: ~D[2026-10-01]},
        # メモだけの記録は「見た」にしない（橙の枠だけ）
        "メモだけ" => %Mark{note: "気になる"},
        "図にいない作品" => %Mark{seen: true}
      }

      assert RelationsLive.seen?(marks, "見た作品")
      refute RelationsLive.seen?(marks, "メモだけ")
      assert RelationsLive.marked?(marks, "メモだけ")
      refute RelationsLive.seen?(marks, "印なし")
      assert RelationsLive.seen_count(marks, nodes) == 1
      assert RelationsLive.seen_count(marks, nil) == 0

      # しおりの付いた札は名前を左へ寄せる（しおりに被らないように）
      node = %{name: "見た作品", label_width: 200, label_height: 40}
      assert RelationsLive.name_x(node, false) == 0
      assert RelationsLive.name_x(node, true) < 0
    end

    test "見ていない作品だけにすると、見た作品を除いた図を描く" do
      relation =
        Chidori.Relations.Graph.from_docs(
          [
            %{"title" => "見た作品", "tags" => ~w(映画 年代:1990 国:日本 監督:甲), "body" => ""},
            %{"title" => "まだの作品", "tags" => ~w(映画 年代:2000 国:日本 監督:甲), "body" => ""}
          ],
          Chidori.Relations.Films.graph_spec()
        )

      marks = %{"見た作品" => %Mark{seen: true}, "まだの作品" => %Mark{note: "気になる"}}
      base = %{review_filter: nil, changed_only: false, style_filter: nil, marks: marks}

      all = RelationsLive.shown(relation, Map.put(base, :unseen_only, false))
      assert length(all.nodes) == 2

      unseen = RelationsLive.shown(relation, Map.put(base, :unseen_only, true))
      # メモだけの記録は「見た」に入らない
      assert Enum.map(unseen.nodes, & &1.name) == ["まだの作品"]

      # いまは見られない印の作品も隠す（出すと決めたときだけ出す）
      marks2 = Map.put(marks, "まだの作品", %Mark{unavailable_on: ~D[2026-10-26]})
      base2 = %{base | marks: marks2}

      relation3 =
        Chidori.Relations.Graph.from_docs(
          [
            %{"title" => "見た作品", "tags" => ~w(映画 年代:1990 国:日本), "body" => ""},
            %{"title" => "まだの作品", "tags" => ~w(映画 年代:2000 国:日本), "body" => ""},
            %{"title" => "見られる作品", "tags" => ~w(映画 年代:2010 国:日本), "body" => ""}
          ],
          Chidori.Relations.Films.graph_spec()
        )

      names = &Enum.sort(Enum.map(RelationsLive.shown(relation3, &1).nodes, fn n -> n.name end))
      assert names.(Map.put(base2, :unseen_only, true)) == ["見られる作品"]

      assert names.(base2 |> Map.put(:unseen_only, true) |> Map.put(:unavailable_shown, true)) ==
               ["まだの作品", "見られる作品"]

      shown = RelationsLive.shown(relation, base2)
      assert length(shown.nodes) == 2
      assert RelationsLive.unavailable?(marks2, "まだの作品")
      assert RelationsLive.unavailable_count(marks2, relation.nodes) == 1
      assert RelationsLive.unavailable_rows(marks2, relation.nodes) == [{"まだの作品", ~D[2026-10-26]}]

      # 探して選んだ作品・押した札は、見た作品でも隠さない
      seen_id = Enum.find(relation.nodes, &(&1.name == "見た作品")).id

      for picked <- [%{focus: seen_id}, %{picked: "見た作品"}] do
        shown =
          RelationsLive.shown(relation, base |> Map.put(:unseen_only, true) |> Map.merge(picked))

        assert "見た作品" in Enum.map(shown.nodes, & &1.name)
      end
    end

    test "映画の図は見た作品を隠して開く（名前を指して開いたときは隠さない）", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/relations?view=films")
      assert :sys.get_state(live.pid).socket.assigns.unseen_only

      {:ok, live, _html} = live(conn, ~p"/relations?view=films&focus=七人の侍")
      refute :sys.get_state(live.pid).socket.assigns.unseen_only

      {:ok, live, _html} = live(conn, ~p"/relations?view=painters")
      refute :sys.get_state(live.pid).socket.assigns.unseen_only
    end

    test "いまは見られない印は、付けた日ごと残り、外すと（ほかに何も無ければ）記録ごと消える" do
      {:ok, mark} = Marks.put("movies", "見られない映画", %{"unavailable_on" => "2026-10-26"})
      assert mark.unavailable_on == ~D[2026-10-26]
      assert Marks.get("movies", "見られない映画").unavailable_on == ~D[2026-10-26]

      # 見た記録を書いても印は残る（フォームは印を送らない）
      {:ok, _} = Marks.put("movies", "見られない映画", %{"note" => "メモ"})
      assert Marks.unavailable?(Marks.get("movies", "見られない映画"))

      {:ok, _} = Marks.put("movies", "見られない映画", %{"unavailable_on" => nil, "note" => ""})
      assert Marks.get("movies", "見られない映画") == nil
    end

    test "Wikipedia の記事へのリンクは W のアイコンで、何の記事かは読み上げと説明に持たせる" do
      html =
        render_component(&RelationsLive.wiki_link/1,
          href: "https://ja.wikipedia.org/wiki/x",
          label: "シャイニング (映画)"
        )

      assert html =~ ~s(class="wiki-link")
      assert html =~ ~s|aria-label="シャイニング (映画) を Wikipedia で見る"|
      assert html =~ ">W</text>"
    end

    test "知名度の下限に満たない作品は図から外す（見た・印のある・選んだ作品は残す）" do
      node = fn name, views, tags -> %{name: name, views: views, tags: tags} end

      relation = %{
        nodes: [
          node.("有名作", 50_000, []),
          node.("小品", 2_000, []),
          node.("見た小品", 2_000, []),
          node.("引き継いだ新作", 500, ["記録:新作"]),
          node.("選んだ小品", 1_000, []),
          # 漫画の記事は割り引いても閲覧数が大きいので、話題度が付くまで外す（小説の記事は閲覧数で比べる）
          node.("漫画の実写", 30_000, ["記事:漫画"]),
          node.("小説の映画", 30_000, ["記事:小説"]),
          Map.put(node.("話題の漫画の映画", 30_000, ["記事:漫画"]), :fame_level, 8)
        ]
      }

      assigns = %{fame_floor: 10_000, marks: %{"見た小品" => %Mark{seen: true}}, picked: "選んだ小品"}
      # 引き継いだ作品も、見た記録が無ければほかと同じに比べる
      assert RelationsLive.below_floor(relation, assigns) == ["小品", "引き継いだ新作", "漫画の実写"]
      assert RelationsLive.below_floor(relation, %{assigns | fame_floor: 0}) == []

      # 映画の図は 1 万から開く（ほかの図は絞らない）
      assert RelationsLive.default_fame_floor("films") == 10_000
      assert RelationsLive.default_fame_floor("painters") == 0
      assert RelationsLive.fame_floor_label(3_000) == "月 3,000 閲覧以上"
      assert RelationsLive.fame_floor_label(10_000) == "月 1 万閲覧以上"
    end

    test "探す欄は順位でも探せる（「10位」「#10」。数字だけは題名として探す）" do
      nodes =
        for {name, views} <- [{"一番", 900}, {"二番", 800}, {"三番", 700}, {"1917", 10}],
            do: %{name: name, views: views, radius: 10, years: "2000"}

      relation = %{nodes: nodes}

      names = fn q -> Enum.map(RelationsLive.search(relation, q), & &1.name) end
      assert names.("2位") == ["二番", "三番", "1917"]
      assert names.("＃３") == ["三番", "1917"]
      assert names.("2 位") == ["二番", "三番", "1917"]
      assert [%{rank: 2} | _] = RelationsLive.search(relation, "#2")
      # 数字だけは題名の一部として探す
      assert names.("1917") == ["1917"]
    end

    test "空の探す欄の候補は、絞り込みで外した札を除いて順位の上から 10 件" do
      nodes =
        for n <- 1..14, do: %{name: "作品#{n}", views: 100_000 - n * 1_000, tags: [], radius: 10}

      relation = %{nodes: [%{name: "無名", views: 0, tags: [], radius: 5} | Enum.shuffle(nodes)]}

      names = fn assigns ->
        relation |> RelationsLive.suggestions(assigns) |> Enum.map(& &1.name)
      end

      assert names.(%{style_filter: nil}) == for(n <- 1..10, do: "作品#{n}")

      # 見た作品と、知名度の下限に満たない作品を外す。順位は全体の中のまま
      assigns = %{
        style_filter: nil,
        unseen_only: true,
        marks: %{"作品2" => %Mark{seen: true}},
        fame_floor: 95_000
      }

      assert names.(assigns) == ["作品1", "作品3", "作品4", "作品5"]
      assert [%{rank: 1}, %{rank: 3} | _] = RelationsLive.suggestions(relation, assigns)
    end

    test "札ごとの大きさの順位（同じ数なら同じ順位、閲覧数の無い札は入れない）" do
      relation = %{
        nodes: [
          %{name: "一", views: 900},
          %{name: "二の甲", views: 500},
          %{name: "二の乙", views: 500},
          %{name: "四", views: 100},
          %{name: "無名", views: 0}
        ]
      }

      assert RelationsLive.fame_ranks(relation) == %{"一" => 1, "二の甲" => 2, "二の乙" => 2, "四" => 4}
    end

    test "詳細の知名度は、札の大きさの順位と閲覧数相当・決め方" do
      film = %{name: "原作の映画", views: 12_345, kind: :film, tags: ["記事:漫画"], years: "2010"}

      relation = %{
        nodes: [%{name: "大作", views: 90_000}, film, %{name: "小品", views: 800}]
      }

      assert RelationsLive.fame_rank(relation, film) == %{
               rank: 2,
               total: "3",
               views: "1.2 万閲覧",
               basis: ["原作（漫画）の記事の閲覧数を 2 割に"]
             }

      assert RelationsLive.fame_rank(relation, %{name: "小品", views: 800, kind: :artist}).views ==
               "800 閲覧"

      assert RelationsLive.fame_rank(relation, %{name: "無名", views: 0}) == nil
    end

    test "見た作品の選ぶ口は見た印のある記録だけで、日付を書いていないものは後ろに回る" do
      relation = %{nodes: [%{name: "あ"}, %{name: "い"}, %{name: "う"}, %{name: "え"}]}

      marks = %{
        "あ" => %Mark{seen: true},
        "い" => %Mark{seen: true, seen_on: ~D[2020-01-01]},
        # メモだけ・いまは見られない印だけの記録は「見た」ではない
        "う" => %Mark{note: "行きたい"},
        "え" => %Mark{unavailable_on: ~D[2026-10-01]}
      }

      assert RelationsLive.seen_options(relation, marks) == [
               {"い", "い（2020-01-01）"},
               {"あ", "あ"}
             ]
    end

    test "印の一言は、見たかどうかとメモの有無で変わる" do
      assert RelationsLive.mark_summary(%Mark{seen: true, seen_on: ~D[2026-09-12]}) ==
               "見た（2026-09-12）"

      assert RelationsLive.mark_summary(%Mark{seen: true}) == "見た"
      assert RelationsLive.mark_summary(%Mark{note: "行きたい"}) == "メモあり"
      assert RelationsLive.mark_summary(%Mark{}) == nil
    end
  end

  describe "取り直している最中" do
    alias ChidoriWeb.RelationsLive

    test "ほかの操作を受け付けない" do
      # 届いた図はいま見ているものを丸ごと入れ替えるので、途中で押されたことは
      # 黙って上書きされる —— 押せたのに効かない、という形になる
      assert RelationsLive.busy?(%{step: %{"painters" => "読んでいます"}})
    end

    test "読み終えていれば、ふつうに操作できる" do
      refute RelationsLive.busy?(%{step: %{}})
      refute RelationsLive.busy?(%{step: nil})
      refute RelationsLive.busy?(%{})
    end

    test "覆いだけでなく、操作そのものを止める", %{conn: conn} do
      # 見た目だけ止めても、タブ送りでは押せてしまう。
      # 前のテストが頼んだ読み直しが終わってから開く（走っている間は止まっているのが正しい）
      # 前のテストのスタブが応答を止めていることがある（1 回最長 5 秒で、読み直しの中で
      # 何度か続けて当たる）ので、長めに待つ。**待つのは読み直しが終わるまで**なので、
      # ふだんはすぐ抜ける
      assert wait_until(fn -> settled?(Chidori.Relations.current("painters")) end, 1500)
      {:ok, _live, html} = live(conn, ~p"/relations")

      refute html =~ "is-busy"
      refute html =~ "inert"
    end

    test "立ち直る前のプロセスが走らせたタスクの途中経過は受け取らない" do
      # 途中経過は名前で送られるので、入れ替わったあとのプロセスにも届く。
      # 受けてしまうと、畳む合図は来ないので取り直し中のまま固まる
      restart_relations()
      send(Process.whereis(Chidori.Relations), {:progress, "painters", :reading})

      assert Chidori.Relations.current("painters").step == nil
    end
  end

  # 映画の見出し（切り替えの上）。行き先のリンクと位置の印は機能ごとに違うので外して比べる
  defp movie_intro(html) do
    [_, intro] = String.split(html, ~s(class="relations-intro movie-intro"), parts: 2)
    [intro, _] = String.split(intro, "</section>", parts: 2)

    intro
    |> String.replace(~r/ data-phx-loc="\d+"/, "")
    |> String.replace(~r/ href="[^"]*"/, "")
  end
end
