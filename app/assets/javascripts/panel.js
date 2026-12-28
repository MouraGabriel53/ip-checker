// Abre o popup sem recarregar a lista, para não perder a posição da rolagem.
// Sem JavaScript, os mesmos links funcionam como páginas normais.
function showDialog(dialog) {
  dialog.removeAttribute("open")
  dialog.showModal()
  dialog.addEventListener("close", () => {
    history.replaceState(null, "", dialog.dataset.closeUrl)
    dialog.remove()
  })
}

document.addEventListener("click", async (event) => {
  if (event.ctrlKey || event.metaKey || event.shiftKey) return

  const close = event.target.closest("[data-close]")
  if (close) {
    event.preventDefault()
    return close.closest("dialog").close()
  }

  const link = event.target.closest("a[data-dialog]")
  if (!link) return
  event.preventDefault()
  link.closest("[popover]")?.hidePopover()
  try {
    const response = await fetch(link.href)
    const page = new DOMParser().parseFromString(await response.text(), "text/html")
    if (document.querySelector("dialog[open]")) return // clique duplo abriria dois popups
    const dialog = document.adoptNode(page.querySelector("dialog"))
    document.body.append(dialog)
    showDialog(dialog)
  } catch {
    location.href = link.href
  }
})

// O menu fica na camada de cima do navegador, para a tabela não o cortar;
// por isso a posição ao lado do botão é calculada aqui.
document.addEventListener("toggle", (event) => {
  const menu = event.target
  if (!menu.matches?.(".menu-popup") || event.newState !== "open") return
  const button = document.querySelector(`[popovertarget="${menu.id}"]`).getBoundingClientRect()
  const below = button.bottom + 4
  const top = below + menu.offsetHeight > innerHeight ? button.top - menu.offsetHeight - 4 : below
  menu.style.top = `${Math.max(8, top)}px`
  menu.style.left = `${Math.max(8, button.right - menu.offsetWidth)}px`
}, true)
document.addEventListener("scroll", () => document.querySelector(".menu-popup:popover-open")?.hidePopover(), true)

const initial = document.querySelector("dialog[open]")
if (initial) showDialog(initial)

// Depois de "Varrer agora", espera o resultado e recarrega a lista.
const waiting = document.querySelector("[data-scan-url]")
if (waiting) {
  const deadline = Date.now() + 60_000
  const timer = setInterval(async () => {
    const result = await fetch(waiting.dataset.scanUrl).then((r) => r.json()).catch(() => ({}))
    if (result.done) location.replace(waiting.dataset.doneUrl)
    else if (Date.now() > deadline) {
      clearInterval(timer)
      delete waiting.dataset.scanUrl // libera a atualização automática
      waiting.textContent = "A varredura não terminou em 1 minuto. No servidor, veja: journalctl -u ip-checker@scan -n 30"
    }
  }, 1500)
}

// Busca enquanto digita. O servidor continua filtrando; aqui só são trocadas as
// partes da página que dependem do filtro. O campo fica intacto, com foco e cursor.
const search = document.querySelector("[data-live-search]")
if (search) {
  let timer
  let request

  const load = async (canReplace = () => true) => {
    request?.abort() // uma resposta antiga não pode sobrescrever a mais nova
    request = new AbortController()
    const url = new URL(search.action)
    for (const [name, value] of new FormData(search)) if (value.trim()) url.searchParams.set(name, value)

    const response = await fetch(url, { signal: request.signal })
    if (!response.ok) throw new Error(response.status)
    const page = new DOMParser().parseFromString(await response.text(), "text/html")
    const parts = [...document.querySelectorAll("[data-live]")]
      .map((part) => [part, page.querySelector(`[data-live="${part.dataset.live}"]`)])
    if (parts.some(([, fresh]) => !fresh)) throw new Error("a resposta não é a lista")
    if (!canReplace()) return

    const scrolled = document.querySelector(".scroll")?.scrollLeft
    // Trocar só o que mudou evita que o leitor de tela repita os mesmos alertas.
    for (const [part, fresh] of parts) if (part.outerHTML !== fresh.outerHTML) part.replaceWith(fresh)
    if (scrolled) document.querySelector(".scroll")?.scrollTo(scrolled, 0)
    history.replaceState(null, "", url) // sem criar uma entrada no Voltar por letra
    document.querySelector("[data-offline]").hidden = true
  }

  const run = async () => {
    clearTimeout(timer)
    try {
      await load()
    } catch (error) {
      if (error.name !== "AbortError") search.submit()
    }
  }

  // A cada minuto, sem varrer: só relê o banco. Popup ou menu aberto adia para o minuto seguinte.
  const idle = () => !document.querySelector("dialog[open], .menu-popup:popover-open, [data-scan-url]")
  setInterval(async () => {
    if (!idle()) return
    try {
      await load(idle)
    } catch (error) {
      if (error.name !== "AbortError") document.querySelector("[data-offline]").hidden = false
    }
  }, 60_000)

  search.addEventListener("input", (event) => {
    clearTimeout(timer)
    if (!event.isComposing) timer = setTimeout(run, 300)
  })
  // Acentos digitados em duas teclas só valem quando a letra termina.
  search.addEventListener("compositionend", () => {
    clearTimeout(timer)
    timer = setTimeout(run, 300)
  })
  search.addEventListener("submit", (event) => {
    event.preventDefault()
    run()
  })
}

// "Testar" troca só o resultado, para não apagar a senha digitada:
// o servidor nunca devolve a senha para a tela.
const testButton = document.querySelector("[data-test]")
testButton?.form.addEventListener("submit", async (event) => {
  if (event.submitter !== testButton) return
  event.preventDefault()
  const form = testButton.form
  const result = form.querySelector("[data-result]")
  const body = new FormData(form, testButton)
  testButton.disabled = true
  testButton.textContent = "Testando..."
  result.replaceChildren()
  try {
    const response = await fetch(form.action, { method: "POST", body })
    const page = new DOMParser().parseFromString(await response.text(), "text/html")
    result.replaceChildren(...page.querySelector("[data-result]").childNodes)
  } catch {
    result.innerHTML = '<p class="message problem" role="alert">O painel não respondeu. Tente de novo.</p>'
  }
  testButton.disabled = false
  testButton.textContent = "Testar"
})
