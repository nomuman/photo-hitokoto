const text = {
  th: ['รูปนี้ว่าไง', 'รูปนี้คุณจะเขียนว่าอะไรดี', 'เปิดรูปในแอปบน iPhone', 'เก็บคำบรรยายไว้อ่านคนเดียวได้ คุณจะอ่านโพสต์อื่นในโจทย์เดียวกันได้ตราบใดที่ยังเผยแพร่คำบรรยายของคุณในโจทย์นั้นอยู่', 'ไม่มีแอปใช่ไหม ลองดูรูปที่ได้รับแล้วส่งคำบรรยายกลับไปหาเพื่อนสิ'],
  vi: ['Ảnh nói gì?', 'Bạn sẽ viết gì cho ảnh này?', 'Mở ảnh trong ứng dụng iPhone', 'Bạn có thể lưu chú thích riêng tư. Bạn chỉ đọc được chú thích của người khác khi vẫn còn ít nhất một chú thích của bạn được đăng cho cùng ảnh đó.', 'Chưa có ứng dụng? Xem ảnh trong tin nhắn và gửi một câu chú thích cho người đã gửi ảnh.'],
  ja: ['写真でひとこと', 'あなたなら、なんて言う？', 'iPhoneアプリでお題を開く', 'ひとことは「自分だけに保存」できます。自分のひとことを公開している間だけ、同じお題の投稿が読めます。', 'アプリがなくても、写真を送ってくれた人にメッセージでひとこと返せます。'],
  en: ['Caption This!', 'How would you caption it?', 'Open in the iPhone app', 'You can keep your caption private. To read other answers, keep yours published for this prompt.', 'No app? Look at the photo in the message and send a caption back to your friend.'],
  ko: ['사진에 한마디', '어떤 말을 붙이고 싶나요?', 'iPhone 앱에서 사진 열기', '나만 보도록 저장할 수 있어요. 같은 주제에 내 한마디를 공개하는 동안 다른 답도 읽을 수 있어요.', '앱이 없나요? 받은 사진을 보고 보내 준 사람에게 한마디로 답해 보세요.'],
  'zh-Hans': ['看图说一句', '换作你，会怎么说？', '在 iPhone 应用中打开题目', '可以只保存给自己看。只有在同一期题目下公开自己的一句话时，才能阅读其他回答。', '没有安装应用？看看收到的照片，给发图的人回一句吧。'],
  'zh-Hant': ['看圖說一句', '換作你，會怎麼說？', '在 iPhone App 中開啟題目', '可以只儲存給自己看。只有在同一期題目下公開自己的一句話時，才能閱讀其他回答。', '沒有安裝 App？看看收到的照片，回一句話給傳照片的人吧。'],
  es: ['Foto Hitokoto', '¿Qué frase le pondrías?', 'Abrir en la app para iPhone', 'Puedes guardar tu respuesta en privado. Solo verás las de los demás mientras la tuya esté publicada en este reto.', '¿No tienes la app? Mira la foto del mensaje y responde con una frase a quien te la envió.'],
  fr: ['Photo Hitokoto', 'Quelle légende proposeriez-vous ?', 'Ouvrir dans l’app iPhone', 'Vous pouvez garder votre réponse privée. Les autres réponses sont visibles tant que la vôtre est publiée pour ce défi.', 'Pas d’application ? Regardez la photo reçue et répondez par une phrase à la personne qui vous l’a envoyée.'],
  de: ['Foto Hitokoto', 'Was würdest du dazuschreiben?', 'In der iPhone-App öffnen', 'Du kannst deine Antwort privat speichern. Andere Antworten siehst du nur, solange deine eigene für diese Aufgabe veröffentlicht ist.', 'Keine App? Schau dir das Foto in der Nachricht an und schick der Person einen Satz dazu zurück.'],
  it: ['Foto Hitokoto', 'Che didascalia scriveresti?', 'Apri nell’app per iPhone', 'Puoi salvare la tua risposta in privato. Vedi le altre solo finché la tua è pubblicata per questa sfida.', 'Non hai l’app? Guarda la foto nel messaggio e rispondi con una frase a chi te l’ha mandata.'],
  pt: ['Foto Hitokoto', 'Que legenda você daria?', 'Abrir no app para iPhone', 'Você pode guardar sua resposta em particular. Só verá as outras enquanto a sua estiver publicada neste desafio.', 'Não tem o app? Veja a foto na mensagem e responda com uma frase a quem enviou.'],
  id: ['Foto Hitokoto', 'Apa komentarmu untuk foto ini?', 'Buka di aplikasi iPhone', 'Kamu bisa menyimpan jawaban untuk diri sendiri. Jawaban lain bisa dibaca selama jawabanmu untuk tantangan ini dipublikasikan.', 'Tidak punya aplikasinya? Lihat foto di pesan dan balas dengan satu kalimat kepada pengirimnya.'],
  ar: ['صورة وكلمة', 'ماذا تكتب عن هذه الصورة؟', 'افتح الصورة في تطبيق iPhone', 'يمكنك حفظ تعليقك لنفسك. تظهر التعليقات الأخرى على هذا التحدي ما دام تعليقك منشورًا.', 'ليس لديك التطبيق؟ انظر إلى الصورة في الرسالة وأجب من أرسلها إليك بجملة واحدة.']
}

export function appName(lang) {
  return text[lang][0]
}

export function language(header) {
  let choice = header && header !== '*' ? 'en' : 'ja'
  let best = 0
  for (const entry of (header ?? '').slice(0, 512).split(',')) {
    const match = /^([a-z]{2,3}(?:-[a-z0-9]+)*)(?:\s*;\s*q=(0(?:\.\d{0,3})?|1(?:\.0{0,3})?))?$/.exec(entry.trim().toLowerCase())
    if (!match) continue
    const parts = match[1].split('-')
    const key = parts[0] === 'zh'
      ? (parts.some(part => ['hant','tw','hk','mo'].includes(part)) && !parts.includes('hans') ? 'zh-Hant' : 'zh-Hans')
      : parts[0]
    const weight = Number(match[2] ?? 1)
    if (weight > best && Object.hasOwn(text, key)) {
      choice = key
      best = weight
    }
  }
  return choice
}

export function promptPage(path, preferences, now) {
  const match = /^\/photo\/(0|[1-9]\d{0,5})\.(9|18)$/.exec(path)
  if (!match) return null
  const day = Number(match[1])
  const slot = Number(match[2])
  if (Date.parse('2026-12-27T00:00:00+09:00') + (day * 24 + slot) * 3600000 > now) return null
  const number = String(day * 2 + (slot === 9 ? 1 : 2)).padStart(3, '0')
  const lang = language(preferences)
  const [name, question, open, hint, reply] = text[lang]
  const body = `<!doctype html>
<html lang="${lang}" dir="${lang === 'ar' ? 'rtl' : 'ltr'}">
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${name} · No. ${number}</title>
<style>
*{box-sizing:border-box}
body{background:#faf8f2;color:#24221f;font:1rem/1.65 system-ui,sans-serif;margin:0}
main{margin:auto;max-width:31rem;padding:clamp(2rem,13vh,7rem) 1.45rem 2rem;overflow-wrap:anywhere}
header{display:flex;justify-content:space-between;align-items:baseline;gap:.6rem;flex-wrap:wrap;border-bottom:1px solid #c4c1b8;padding-block-end:1rem}
header bdi{font:600 .92rem ui-monospace,monospace;color:#a7361d}
h1{font-size:clamp(1.65rem,7.4vw,2.15rem);line-height:1.34;margin:1.7em 0 .7em;text-wrap:balance}
p{color:#5b574f;text-wrap:pretty}
a{display:block;text-align:center;margin:1.7rem 0 2.5rem;padding:.87rem;border-radius:12px;color:#fff;background:#24221f;font-weight:600;text-decoration:none}
a:focus-visible{outline:3px solid #c04426;outline-offset:5px}
aside{padding-block-start:1.2rem;border-top:1px solid #c4c1b8;font-size:.94rem}
@media(prefers-color-scheme:dark){body{color:#fcf8ef;background:#191815}header bdi{color:#ff9b80}p{color:#ccc8bf}a{color:#191815;background:#fcf8ef}}
</style>
<main>
<header><strong>${name}</strong><bdi dir="ltr">No. ${number}</bdi></header>
<h1>${question}</h1>
<p>${hint}</p>
<a href="hitokoto://photo/${day}.${slot}">${open}</a>
<aside>${reply}</aside>
</main></html>`
  return { lang, body }
}
