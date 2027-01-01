// 関連図の操作。**共通の仕組み**（`./pan_zoom`）に、この図だけの事情を足したものです。
//
// 足しているのは 10 こ ——
//
//   ・寄っても札を大きくしない（札の倍率の元になる値を図に置く）
//   ・年代と地域の札を画面の端に留める（図と一緒に流すと、少し引きずっただけで
//     年表が画面の外へ出て、いま何時代を見ているのか読めなくなる）
//   ・見ている範囲をサーバーへ知らせる（**サーバーはそこだけを描く**）
//   ・探して選んだ人を真ん中に置く（倍率は変えない）
//   ・探して選んだ札の波紋を、拡大率に関わらず同じ幅だけ広げる
//   ・札を目立たせている間に余白を押したら、目立たせるのをやめる
//   ・札のすぐ近くの押し込みは、線より札を押したことにする
//   ・地域の札は下端に留め、図の上下は道具の段と地域の札のぶん空ける（`insets`）
//   ・映画の図だけのアプリ（/films）では、いつも画面いっぱいに描く
//   ・全画面の中で詳細を開いたら、詳細が見える形の全画面に切り替える
import {panZoom} from "./pan_zoom"

// 年代の札を画面のどれだけ内側に置くか（px）と、画面上での字の大きさ（px）
const LABEL_INSET = 8
const LABEL_PX = 11

// 全画面のとき、図に重ねた道具の段と図の上端のあいだ（px）
const BAR_GAP = 6

// 帯の名前（「日本」と本数の 2 行）が取る高さ（px）。図の下にこのぶん空ける
const LABEL_BAND = 2 * LABEL_PX + 6

// 探して選んだ札から広がる波紋が、札の縁からどこまで外へ出るか（画面の px）
const RIPPLE_PX = 18

// 寄ったときに、小さい札の名前をこの大きさ（px）までは育てる（サーバーの `@min_name_px`・CSS の式と揃える）
const MIN_NAME_PX = 12

// 見ている範囲を知らせるまでの落ち着き待ち（ミリ秒）。引きずっている最中に
// 毎フレーム送ると、往復のたびに描き直しが挟まってかえって固まる
const REPORT_DELAY = 140

// 札の縁からこれだけ離れた押し込みまでは、札を押したことにする（px）。指は線の当たり判定より
// 札を優先したい（線の当たり判定は指で触る画面で 34px）
const NODE_SLOP_TOUCH = 14
const NODE_SLOP_MOUSE = 4

// 拡大の上限。小さい札を読める大きさまで寄るには、8 倍では足りない
const MAX_SCALE = 40

// 指で触る画面か。**画面の幅ではなく入力の種類で見る** —— 幅で分けると、
// 窓を狭くしただけの PC が「スマホ扱い」になって、押すたびに全画面へ飛ぶ
const touchLike = () =>
  window.matchMedia && window.matchMedia("(pointer: coarse)").matches

export default panZoom({
  // 全体表示より小さくしても読めるものが増えないので、**下は全体表示の倍率**。
  // 画家の図は縦に長く、1 倍（幅いっぱい）を下限にしていた頃は、開いたときに
  // 下のほうが器からはみ出して全体が見えなかった
  minScale: 0.02,
  fitFloor: true,
  // 全画面では高さいっぱいに広げる（縦長の画面で、幅に合わせたままだと下が大きく余った）
  fillOnFullscreen: true,
  // 普段は道具の段を図の外（器の中の上）に置くので、器ではなく図の大きさで測る
  measureSvg: true,
  maxScale: MAX_SCALE,

  // 探す欄と道具の上では図を動かさない（字を打つ口・選ぶ口なので）
  skip: "[data-zoom], .relation-bar, .relation-hint",

  // 映画の図だけのアプリ（`/films`。器の `data-app`）は、いつも画面いっぱい。全画面と同じ扱いにする
  // （道具の段を図に重ねて端を空ける・余白を押しても全画面へ飛ばない）
  isApp() {
    return this.el.dataset.app !== undefined
  },

  inFullscreen() {
    return this.isApp() || !!document.fullscreenElement || !!this.faux
  },

  // 図を出せる場所の縦横比（道具の段と帯の名前を除いた高さ ÷ 幅）を知らせる。サーバーが図の縦か横の
  // 間隔をこれに合わせて広げ、全体を出したときに画面を使い切る（縦長の画面では下が、横長の画面では
  // 左右が大きく余っていた）。返ってきた図は大きさが変わるので、共通の仕組みが全体に合わせ直す
  tellRoom() {
    const box = this.frameBox()
    const {top, bottom} = this.margins(box)
    if (!(box.width > 0)) { return }
    this.pushEvent("room", {ratio: Math.round((box.height - top - bottom) / box.width * 1000) / 1000})
  },

  // 繋ぎ直すとサーバーの側の控えが無くなるので、もう一度知らせる
  reconnected() {
    if (this.isApp()) { this.tellRoom() }
  },

  started() {
    if (this.isApp()) {
      this.tellRoom()
      // 端末の向きや窓の大きさが変わったら、全体を出し直す。**指で触る画面では幅が変わったときだけ** ——
      // 探す欄のキーボードの出し入れでは高さだけが変わり、そのたびに見ていた所を離れてしまう
      let {clientWidth: width, clientHeight: height} = this.el
      this.resized = new ResizeObserver(() => {
        const changed =
          this.el.clientWidth !== width || (!touchLike() && this.el.clientHeight !== height)
        width = this.el.clientWidth
        height = this.el.clientHeight
        if (!changed) { this.apply(); return }
        this.fit()
        this.tellRoom()
      })
      this.resized.observe(this.el)
    }
    // 探して選んだ人を真ん中へ。**倍率は変えない**（いま見ている広さのまま、選んだ札を真ん中に置く）。
    // 札が読める大きさまで寄せていた頃は、選ぶたびに図が大きく寄って、周りとの位置関係が見えなくなった。
    // 小さい札も、選んだ札はサーバーが大きさに関わらず描く
    this.handleEvent("focus", ({x, y}) => this.centerOn(x, y))
    // 詳細を開いたとき。**本物の全画面の中では、全画面にした器の外は描かれない** —— 詳細は器の外に
    // 重ねて出すので、開いても見えなかった。見た目の同じ代わりの形（器を広げる）に切り替える。
    // 閉じても全画面のまま
    this.handleEvent("modal_open", () => {
      if (document.fullscreenElement === this.el) {
        document.exitFullscreen().then(() => this.fauxFullscreen()).catch(() => {})
      }
    })
  },

  painted() {
    this.sizeNodes()
    this.pinLabels()
    this.sizeRipple()
    this.report()
  },

  stopped() {
    clearTimeout(this.reportTimer)
    if (this.resized) { this.resized.disconnect() }
  },

  // 図の余白を押したら全画面。**指で触る画面だけ**にする —— 狭い画面では図が
  // 小さすぎて全画面がないと読めないが、PC では窓のまま拡大すれば足りるので、
  // 押すたびに全画面へ飛ぶのは邪魔なだけ（ボタンからは PC でも入れる）。
  // 丸を押したときは代表作が開くので邪魔しない
  tapped(ev) {
    // **図の外（道具の段・案内）の押し込みは図の操作にしない**（段は器の中にあるので、ここへ届く。
    // 探す欄を押しただけで全画面へ飛んでいた）
    if (!this.svg || !this.svg.contains(ev.target)) { return }
    // **札のすぐ近くの押し込みは札を押したことにする。** 線の当たり判定は指で触る画面では 34px あり、
    // 線は札の真ん中へ入っていくので、小さな札の縁を押すと線の側に取られる（1 回目で立たせた札の
    // 線が、2 回目の押し込みを横取りして詳細が開かなかった）
    if (!ev.target.closest(".relation-node")) {
      const near = this.nodeNear(ev.clientX, ev.clientY)
      if (near) {
        ev.stopPropagation()
        ev.preventDefault()
        this.pushEvent("show_node", {name: near.getAttribute("phx-value-name")})
        return
      }
    }
    const onNode = ev.target.closest(".relation-node")
    // 札を目立たせている間の余白は「目立たせるのをやめる」。全画面へは飛ばない
    // （トピックの網と同じ）。札を押したときはサーバーが決める（1 回目は目立たせ、2 回目は詳細）
    if (!onNode && !ev.target.closest(".edge-target") && this.el.classList.contains("has-pick")) {
      this.pushEvent("unpick", {})
      return
    }
    // 全画面の中の余白は何もしない（代わりの形の全画面で押すと、全画面を抜けていた）
    if (touchLike() && !onNode && !this.inFullscreen()) {
      this.fullscreen()
    }
  },

  // 押した点から NODE_SLOP px 以内に縁がある札（いちばん近いもの）。札の外側の押し込みだけに使う
  nodeNear(x, y) {
    if (!this.svg || !(x >= 0) || !(y >= 0)) { return null }
    const slop = touchLike() ? NODE_SLOP_TOUCH : NODE_SLOP_MOUSE
    let best = null
    let bestGap = Infinity
    for (const node of this.svg.querySelectorAll(".relation-node")) {
      const r = node.getBoundingClientRect()
      const gap = Math.hypot(Math.max(r.left - x, 0, x - r.right), Math.max(r.top - y, 0, y - r.bottom))
      if (gap <= slop && gap < bestGap) {
        best = node
        bestGap = gap
      }
    }
    return best
  },

  // 図の端に空ける幅（px）。**上は図に重ねた探す欄の段の下**（全画面のとき。普段は段が図の外にあるので 0）、
  // **下は帯の名前**（下端に貼り付ける）。図の端の札が道具や帯の名前の裏に入らないように
  // **右は、全画面の狭い画面で道具を右端に縦に並べたときだけ**、その幅（右上の札がボタンの裏に入った）
  insets() {
    const frame = this.frameBox()
    const full = this.el.classList.contains("is-full")
    const bar = full && this.el.querySelector(".relation-find")
    const tools = full && this.el.querySelector(".relation-tools")
    const top = bar ? Math.max(0, bar.getBoundingClientRect().bottom - frame.top + BAR_GAP) : 0
    const column = tools && getComputedStyle(tools).flexDirection === "column"
    const right = column ? Math.max(0, frame.right - tools.getBoundingClientRect().left + BAR_GAP) : 0
    return {top, bottom: LABEL_BAND + LABEL_INSET, right}
  },

  // 年代の札を画面の左端に、帯の名前を下端に留める。
  //
  // **縦（年代）と横（地域）は図と一緒に動かす** —— そこがずれたら軸の意味が無い。
  // 留めるのは反対側だけ。字の大きさは倍率で割り戻して、拡大しても同じ大きさに見せる
  pinLabels() {
    const view = this.view
    if (!view || !(view.ppu > 0) || !this.svg) { return }

    const labels = this.svg.querySelector("[data-pinned-labels]")
    if (labels) {
      // 画面の左端（LABEL_INSET px 内側）に来る図の座標。札は x=8 に書いてあるので、
      // そこからの差を transform で足す
      const target = view.x + LABEL_INSET / view.ppu
      labels.setAttribute("transform", `translate(${target - 8}, 0)`)
      labels.style.fontSize = `${LABEL_PX / view.ppu}px`
    }

    const top = this.svg.querySelector("[data-pinned-top]")
    if (top) {
      // 2 行目（本数）の下端が下から LABEL_INSET px に来るように、1 行目の位置を決める
      const baseline = view.h * view.ppu - LABEL_INSET - LABEL_PX * 1.4
      top.setAttribute("transform", `translate(0, ${view.y + baseline / view.ppu})`)
      top.style.fontSize = `${LABEL_PX / view.ppu}px`
      // 帯の名前は、帯の見えている部分の真ん中に置く。寄ると帯の真ん中が画面の外へ出て、
      // いま見ている列がどの国か読めなくなる。見えていない帯の名前は出さない
      const left = view.x
      const right = view.x + view.w
      for (const text of top.querySelectorAll("text[data-left]")) {
        const from = Math.max(parseFloat(text.dataset.left), left)
        const to = Math.min(parseFloat(text.dataset.right), right)
        const x = String((from + to) / 2)
        text.style.display = to > from ? "" : "none"
        text.setAttribute("x", x)
        for (const span of text.querySelectorAll("tspan")) { span.setAttribute("x", x) }
      }
    }
  },

  // **寄っても札は大きくしない。** 札の倍率は CSS が図の `--zoom`（全体から何倍に寄ったか）と `--ppu`
  // （図の 1 単位が画面の何 px か）から出す（`.relation-node` の transform。サーバーの `node_scale/2` と
  // 同じ式）。ここで置けば、サーバーが描き直すのを待たずに、寄った瞬間から大きさが保たれる
  sizeNodes() {
    if (!this.svg || !this.view || !(this.view.ppu > 0)) { return }
    this.svg.style.setProperty("--zoom", String(this.zoom()))
    this.svg.style.setProperty("--ppu", String(this.view.ppu))
  },

  // 札を描く倍率（CSS の式の写し。波紋の広がりを割り戻すのに使う）
  nodeScale(font) {
    const ppu = this.view.ppu
    return Math.min(1, Math.max(1 / this.zoom(), MIN_NAME_PX / (Math.max(font, 0.1) * ppu)))
  },

  // 波紋の広がりを画面の px で決める。札に合わせた広がりだと、引いて見ているときに札ごと小さくなって
  // 見えない。波紋も札と同じ倍率で描くので、そのぶん割り戻す
  sizeRipple() {
    const ripple = this.svg && this.svg.querySelector("[data-focus-ripple]")
    if (!ripple || !this.view || !(this.view.ppu > 0)) { return }
    const font = parseFloat(ripple.style.getPropertyValue("--font")) || MIN_NAME_PX
    ripple.style.setProperty("--gap", `${RIPPLE_PX / this.view.ppu / this.nodeScale(font)}px`)
  },

  // いま見ている範囲を図の座標で知らせる。**サーバーはここだけを描く。**
  report() {
    const view = this.view
    if (!view) { return }
    clearTimeout(this.reportTimer)
    this.reportTimer = setTimeout(() => {
      this.pushEvent("viewport", {x: view.x, y: view.y, w: view.w, h: view.h, ppu: view.ppu, zoom: this.zoom()})
    }, REPORT_DELAY)
  },
})
