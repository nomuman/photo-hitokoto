function createReviewDesk() {
  const root = document.getElementById('review')
  const title = document.getElementById('title')
  const lock = document.getElementById('lock')
  const settings = document.getElementById('settings')
  const text = JSON.parse(document.documentElement.dataset.review)
  const locale = document.documentElement.lang
  const defaultTitle = title.textContent
  const number = value => new Intl.NumberFormat(locale).format(value)
  const bytes = value => Uint8Array.from(atob(value.replaceAll('-', '+').replaceAll('_', '/')), c => c.charCodeAt(0))
  const encode = buffer => btoa(String.fromCharCode(...new Uint8Array(buffer))).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '')
  let serial = 0
  let timer
  let authenticating = false
  let opening = false

  function element(type, value, style) {
    const node = document.createElement(type)
    if (value != null) node.textContent = value
    if (style) node.className = style
    return node
  }

  function button(label, handler, style) {
    const node = element('button', label, style)
    node.type = 'button'
    node.onclick = handler
    return node
  }

  function clear() {
    serial++
    clearTimeout(timer)
    root.replaceChildren()
    root.hidden = lock.hidden = true
    title.textContent = defaultTitle
    settings.classList.remove('compact')
    document.getElementById('action').classList.remove('outline')
    document.body.classList.remove('reading')
  }

  function screen(heading, reading = false, focus = true) {
    root.replaceChildren()
    root.hidden = false
    title.textContent = heading
    lock.hidden = !reading
    document.body.classList.toggle('reading', reading)
    settings.classList.add('compact')
    document.getElementById('action').classList.add('outline')
    if (focus) {
      window.scrollTo(0, 0)
      title.focus({ preventScroll: true })
    }
  }

  async function send(route, body) {
    const res = await fetch('/alerts/review/' + route, {
      method: 'POST', body: JSON.stringify(body), cache: 'no-store', redirect: 'error',
      headers: { 'Content-Type': 'application/json', 'X-Hitokoto-Review': '1' },
      signal: AbortSignal.timeout(15_000)
    })
    const value = await res.json()
    if (res.status === 429) throw new Error('slow')
    if (!res.ok) throw new Error(value.error || 'error')
    return value
  }

  function errorScreen(error) {
    clear()
    screen(defaultTitle)
    const key = ['denied', 'stale', 'passkey', 'slow', 'expired'].includes(error.message) ? error.message : 'error'
    const message = element('p', text[key], 'warning')
    message.setAttribute('role', 'alert')
    root.append(message, button(text.retry, () => open()))
  }

  function failure(error, turn) {
    if (turn === serial && !document.hidden) errorScreen(error)
  }

  async function open() {
    if (document.hidden || authenticating) return
    clear()
    const turn = serial
    opening = true
    try {
      const result = await send('begin', { operation: 'open' })
      if (turn !== serial || document.hidden) return
      screen(defaultTitle, false, false)
      if (result.mode === 'off') {
        root.append(element('p', text.off), button(text.retry, () => open(), 'outline'))
      } else if (!window.PublicKeyCredential || !navigator.credentials) {
        root.append(element('p', text.passkey, 'warning'))
      } else if (result.mode === 'setup') {
        enterCode()
      } else {
        gate(result.options)
      }
    } catch (error) {
      failure(error, turn)
    } finally {
      if (turn === serial) opening = false
    }
  }

  function gate(options, created = false) {
    screen(defaultTitle, false, created)
    const until = Date.now() + 100_000
    root.append(element('p', created ? text.saved : text.help),
      button(text.open, () => Date.now() >= until ? open() : approve(options, 'open')))
  }

  function enterCode(message) {
    screen(defaultTitle, false, !!message)
    const label = element('label', text.code)
    label.htmlFor = 'code'
    const input = element('input')
    input.id = 'code'
    input.inputMode = 'numeric'
    input.autocomplete = 'one-time-code'
    input.type = 'password'
    input.dir = 'ltr'
    input.maxLength = 12
    const submit = button(text.check, async () => {
      const code = input.value
      input.value = ''
      submit.disabled = true
      const turn = ++serial
      try {
        const result = await send('begin', { operation: 'enroll', code })
        if (turn !== serial || document.hidden) return
        if (result.mode !== 'create') return errorScreen(new Error('expired'))
        screen(defaultTitle)
        root.append(element('p', text.createNote), button(text.create, () => approve(result.options, 'enroll')))
      } catch (error) {
        if (error.message === 'code' && turn === serial) return enterCode(text.wrong)
        failure(error, turn)
      }
    })
    submit.disabled = true
    input.oninput = () => {
      input.value = input.value.normalize('NFKC').replace(/[^0-9]/g, '')
      submit.disabled = input.value.length !== 12
    }
    input.onkeydown = event => {
      if (event.key === 'Enter' && !submit.disabled) submit.click()
    }
    if (message) root.append(element('p', message, 'warning'))
    root.append(element('p', text.setup), label, input, submit)
  }

  async function credential(options, enrolling) {
    const publicKey = { ...options, challenge: bytes(options.challenge) }
    if (enrolling) publicKey.user = { ...options.user, id: bytes(options.user.id) }
    else publicKey.allowCredentials = options.allowCredentials.map(item => ({ ...item, id: bytes(item.id) }))
    const key = enrolling
      ? await navigator.credentials.create({ publicKey })
      : await navigator.credentials.get({ publicKey })
    if (!key) throw new Error('passkey')
    const response = { clientDataJSON: encode(key.response.clientDataJSON) }
    if (enrolling) response.attestationObject = encode(key.response.attestationObject)
    else {
      response.authenticatorData = encode(key.response.authenticatorData)
      response.signature = encode(key.response.signature)
      if (key.response.userHandle) response.userHandle = encode(key.response.userHandle)
    }
    return { id: key.id, rawId: encode(key.rawId), type: key.type, response, clientExtensionResults: {} }
  }

  async function approve(options, operation) {
    if (authenticating || document.hidden) return
    const turn = ++serial
    clearTimeout(timer)
    authenticating = true
    screen(defaultTitle, true)
    root.append(element('p', text.wait))
    lock.hidden = true
    try {
      const enrolling = operation === 'enroll'
      const proof = await credential(options, enrolling).catch(() => { throw new Error('passkey') })
      if (turn !== serial) return
      const result = await send('finish', { challenge: options.challenge, credential: proof })
      if (turn !== serial || document.hidden) return
      if (enrolling) {
        const login = await send('begin', { operation: 'open' })
        if (turn === serial && !document.hidden && login.options) gate(login.options, true)
        return
      }
      const until = Date.now() + 150_000
      timer = setTimeout(() => errorScreen(new Error('stale')), 150_000)
      showPage(result.page, 0, until, !['open', 'older'].includes(operation))
    } catch (error) {
      failure(error, turn)
    } finally {
      authenticating = false
    }
  }

  function card(item) {
    const area = element('article', null, 'reviewCard')
    const line = element('div', null, 'line meta')
    line.append(element('span', text.reason))
    if (item.reported) {
      const time = new Intl.DateTimeFormat(locale, { dateStyle: 'medium', timeStyle: 'short' })
      line.append(element('time', time.format(item.reported)))
    }
    area.append(line)
    const reasons = Object.entries(item.reasons)
    if (!reasons.length) area.append(element('div', text.missing, 'reason'))
    for (const [key, count] of reasons) {
      const row = element('div', null, 'line reason')
      row.append(element('span', text[key]), element('bdi', number(count)))
      area.append(row)
    }
    const quote = element('blockquote', item.message)
    quote.dir = 'auto'
    area.append(quote)
    if (item.pen) {
      const author = element('div', item.pen, 'author')
      author.dir = 'auto'
      area.append(author)
    }
    const day = new Date(item.day + 'T' + String(item.slot).padStart(2, '0') + ':00:00+09:00')
    const format = new Intl.DateTimeFormat(locale, { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Tokyo' })
    const photo = element('div', null, 'line meta')
    photo.append(element('span', text.photo), element('time', format.format(day)))
    if (item.picture) {
      const details = element('details')
      const summary = element('summary')
      summary.append(photo)
      details.append(summary)
      details.ontoggle = () => {
        if (!details.open || details.querySelector('img')) return
        const image = element('img')
        image.alt = item.picture.alt
        image.referrerPolicy = 'no-referrer'
        image.src = 'https://photo-hitokoto-images.nomuman625.workers.dev/topics/v1/' + item.picture.path
        details.append(image)
      }
      area.append(details)
    } else area.append(photo)
    if (item.suspended) area.append(element('div', text.suspended, 'warning'))
    return area
  }

  function showPage(page, index, until, done = false) {
    if (Date.now() >= until) return errorScreen(new Error('stale'))
    const item = page.items[index]
    screen(text.queue, true)
    if (done) {
      const notice = element('p', text.done, 'result')
      notice.setAttribute('role', 'status')
      root.append(notice)
    }
    if (!item) {
      root.append(element('p', text.empty))
      return
    }
    const back = () => showPage(page, index, until)
    if (page.items.length > 1) {
      const nav = element('nav', null, 'nav')
      const prev = button(text.prev, () => showPage(page, index - 1, until))
      const next = button(text.next, () => showPage(page, index + 1, until))
      prev.disabled = index === 0
      next.disabled = index + 1 === page.items.length
      nav.append(prev, element('span', number(index + 1) + ' / ' + number(page.items.length), 'position'), next)
      root.append(nav)
    }
    root.append(card(item))
    for (const operation of item.suspended ? ['close', 'delete'] : ['restore', 'delete', 'suspend']) {
      root.append(button(text[operation], () => prepare(operation, item, until, back),
        ['restore', 'close'].includes(operation) ? 'light' : 'outline danger'))
    }
    if (page.next && index + 1 === page.items.length) {
      root.append(button(text.older, () => prepare('older', { ref: page.next }, until, back), 'plain'))
    }
  }

  async function prepare(operation, item, until, back) {
    if (Date.now() >= until) return errorScreen(new Error('stale'))
    const turn = ++serial
    screen(text[operation], true)
    root.append(element('p', text.wait))
    try {
      const result = await send('begin', { operation, ref: item.ref })
      if (turn !== serial || document.hidden) return
      if (!result.options || Date.now() >= until) return errorScreen(new Error('stale'))
      screen(text[operation], true)
      if (operation !== 'older') root.append(card(item))
      root.append(element('p', text[operation + 'Note']))
      if (operation === 'suspend' || operation === 'suspendDelete') {
        const group = element('label', null, 'option')
        const input = element('input')
        input.type = 'checkbox'
        input.checked = operation === 'suspendDelete'
        input.onchange = () => prepare(input.checked ? 'suspendDelete' : 'suspend', item, until, back)
        group.append(input, document.createTextNode(text.also))
        root.append(group)
      }
      const execute = () => {
        if (Date.now() >= until) return errorScreen(new Error('stale'))
        approve(result.options, operation)
      }
      root.append(button(text[operation], execute, ['delete', 'suspend', 'suspendDelete'].includes(operation) ? 'solidDanger' : ''),
        button(text.cancel, back, 'plain'))
    } catch (error) {
      failure(error, turn)
    }
  }

  lock.textContent = text.lock
  lock.onclick = () => open()
  document.addEventListener('keydown', event => { if (event.key === 'Escape' && !lock.hidden) open() })
  return {
    open, clear,
    hide() {
      if (!authenticating) clear()
    },
    busy() { return authenticating || opening && !root.hidden }
  }
}
