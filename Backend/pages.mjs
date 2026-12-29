import { appName } from './prompt.mjs'

const copy = {
  ja: [
    '「輪」への招待',
    'この招待を使えるのは「輪」タブがある旧版だけです。今のアプリからは参加できません。',
    '招待リンクが正しくありません。招待した人にリンクを送り直してもらってください。',
    'アプリで招待を見る',
    '輪の名前を確認してから参加できます。開かないときは、届いたリンクをコピーし、「輪」の「招待リンクで参加」に貼り付けてください。このリンクはTestFlightへの招待とは別です。',
    '1人用の招待です。リンクは転送しないでください。',
    'プライバシー'
  ],
  en: [
    'Group invitation',
    'Only older versions with a Groups tab can open this invitation. You can’t join from the current app.',
    'This invitation link is invalid. Ask the sender to share it again.',
    'View invitation in the app',
    'Check the group name before joining. If the app doesn’t open, copy the link you received and paste it into the option to join by link under Groups. This is separate from a TestFlight invitation.',
    'This invitation is for one person. Please don’t forward the link.',
    'Privacy'
  ],
  ko: [
    '모임 초대',
    '‘모임’ 탭이 있는 이전 버전에서만 초대를 사용할 수 있어요. 지금 버전에서는 참여할 수 없어요.',
    '초대 링크가 올바르지 않아요. 초대한 사람에게 다시 보내 달라고 해 주세요.',
    '앱에서 초대 보기',
    '모임 이름을 확인하고 참여하세요. 앱이 열리지 않으면 받은 링크를 복사한 뒤 모임 탭의 초대 링크로 참여하는 곳에 붙여 넣으세요. TestFlight 초대와는 별개예요.',
    '한 사람만 쓸 수 있는 초대예요. 링크를 다른 사람에게 전달하지 마세요.',
    '개인정보 처리방침'
  ],
  'zh-Hans': [
    '小组邀请',
    '只有带“小组”标签页的旧版应用才能使用这个邀请。当前版本无法加入。',
    '邀请链接无效。请让邀请人重新发送链接。',
    '在应用中查看邀请',
    '加入前可以先确认小组名称。如果应用没有打开，请复制收到的链接，在“小组”中找到通过邀请链接加入的选项并粘贴。此邀请与 TestFlight 邀请不同。',
    '此邀请仅限一人使用，请勿转发链接。',
    '隐私政策'
  ],
  'zh-Hant': [
    '群組邀請',
    '只有包含「群組」標籤頁的舊版 App 才能使用這份邀請。目前版本無法加入。',
    '邀請連結無效。請邀請人重新傳送連結。',
    '在 App 中查看邀請',
    '加入前可以先確認群組名稱。如果 App 沒有開啟，請複製收到的連結，在「群組」中找到透過邀請連結加入的選項並貼上。此邀請與 TestFlight 邀請不同。',
    '這份邀請限一人使用，請勿轉傳連結。',
    '隱私權政策'
  ],
  es: [
    'Invitación a un grupo',
    'Esta invitación solo funciona en versiones anteriores con la pestaña de grupos. No puedes unirte desde la versión actual.',
    'El enlace de invitación no es válido. Pide a quien te invitó que te lo envíe de nuevo.',
    'Ver invitación en la app',
    'Comprueba el nombre del grupo antes de unirte. Si la app no se abre, copia el enlace recibido y pégalo en la opción para unirte mediante un enlace en la pestaña de grupos. Esta invitación es distinta de la de TestFlight.',
    'La invitación es para una persona. No reenvíes el enlace.',
    'Privacidad'
  ],
  fr: [
    'Invitation à un groupe',
    'Seules les anciennes versions avec un onglet pour les groupes acceptent cette invitation. La version actuelle ne permet pas de rejoindre un groupe.',
    'Le lien d’invitation est invalide. Demandez à la personne qui vous a invité de vous le renvoyer.',
    'Voir l’invitation dans l’app',
    'Vérifiez le nom du groupe avant de le rejoindre. Si l’app ne s’ouvre pas, copiez le lien reçu et collez-le dans le champ prévu pour rejoindre un groupe par lien, dans l’onglet des groupes. Cette invitation est distincte de celle à TestFlight.',
    'L’invitation est valable pour une seule personne. Ne transférez pas le lien.',
    'Confidentialité'
  ],
  de: [
    'Einladung in eine Gruppe',
    'Diese Einladung funktioniert nur in älteren Versionen mit einem Gruppen-Tab. In der aktuellen App kannst du keiner Gruppe beitreten.',
    'Dieser Einladungslink ist ungültig. Bitte die Person, die dich eingeladen hat, den Link erneut zu senden.',
    'Einladung in der App ansehen',
    'Prüfe vor dem Beitritt den Gruppennamen. Falls sich die App nicht öffnet, kopiere den erhaltenen Link und füge ihn im Gruppen-Tab unter der Option zum Beitritt per Link ein. Diese Einladung ist unabhängig von einer TestFlight-Einladung.',
    'Diese Einladung gilt für eine Person. Bitte leite den Link nicht weiter.',
    'Datenschutz'
  ],
  it: [
    'Invito a un gruppo',
    'Questo invito funziona solo nelle versioni precedenti con la scheda dei gruppi. Non puoi unirti con la versione attuale.',
    'Il link di invito non è valido. Chiedi a chi ti ha invitato di inviartelo di nuovo.',
    'Vedi l’invito nell’app',
    'Controlla il nome del gruppo prima di entrare. Se l’app non si apre, copia il link che hai ricevuto e incollalo nella scheda dei gruppi, scegliendo l’opzione per entrare con un link. Questo invito è distinto da quello a TestFlight.',
    'L’invito vale per una sola persona. Non inoltrare il link.',
    'Privacy'
  ],
  pt: [
    'Convite para um grupo',
    'Este convite só funciona em versões anteriores com a aba de grupos. Não é possível entrar pela versão atual.',
    'O link do convite é inválido. Peça a quem convidou você para enviá-lo de novo.',
    'Ver convite no app',
    'Confira o nome do grupo antes de entrar. Se o app não abrir, copie o link recebido e cole na opção de entrar por link na aba de grupos. Este convite é separado do convite para o TestFlight.',
    'Este convite é para uma só pessoa. Não encaminhe o link.',
    'Privacidade'
  ],
  id: [
    'Undangan grup',
    'Undangan ini hanya bisa digunakan di versi lama yang memiliki tab grup. Kamu tidak bisa bergabung dari versi saat ini.',
    'Tautan undangan tidak valid. Minta pengirim mengirimkannya lagi.',
    'Lihat undangan di aplikasi',
    'Periksa nama grup sebelum bergabung. Jika aplikasi tidak terbuka, salin tautan yang kamu terima dan tempel pada opsi bergabung lewat tautan di tab grup. Undangan ini terpisah dari undangan TestFlight.',
    'Undangan ini untuk satu orang. Jangan teruskan tautannya.',
    'Privasi'
  ],
  ar: [
    'دعوة إلى مجموعة',
    'تعمل هذه الدعوة فقط في الإصدارات القديمة التي تضم علامة تبويب للمجموعات. لا يمكنك الانضمام من الإصدار الحالي.',
    'رابط الدعوة غير صالح. اطلب من مرسل الدعوة إرساله مجددًا.',
    'عرض الدعوة في التطبيق',
    'تحقق من اسم المجموعة قبل الانضمام. إذا لم يفتح التطبيق، انسخ الرابط الذي وصلك وألصقه في خيار الانضمام عبر رابط ضمن علامة تبويب المجموعات. هذه الدعوة منفصلة عن دعوة TestFlight.',
    'الدعوة لشخص واحد. لا تُعد إرسال الرابط.',
    'الخصوصية'
  ],
  th: [
    'คำเชิญเข้ากลุ่ม',
    'ใช้คำเชิญนี้ได้เฉพาะแอปรุ่นเก่าที่มีแท็บกลุ่ม คุณเข้าร่วมจากรุ่นปัจจุบันไม่ได้',
    'ลิงก์เชิญไม่ถูกต้อง โปรดขอให้ผู้เชิญส่งลิงก์มาอีกครั้ง',
    'ดูคำเชิญในแอป',
    'ตรวจสอบชื่อกลุ่มก่อนเข้าร่วม หากแอปไม่เปิด ให้คัดลอกลิงก์ที่ได้รับไปวางในตัวเลือกเข้าร่วมด้วยลิงก์เชิญในแท็บกลุ่ม คำเชิญนี้แยกจากคำเชิญให้ใช้ TestFlight',
    'คำเชิญนี้ใช้ได้คนเดียว โปรดอย่าส่งต่อลิงก์',
    'ความเป็นส่วนตัว'
  ],
  vi: [
    'Lời mời vào nhóm',
    'Lời mời này chỉ dùng được ở phiên bản cũ có thẻ nhóm. Bạn không thể tham gia bằng phiên bản hiện tại.',
    'Liên kết mời không hợp lệ. Hãy nhờ người mời gửi lại liên kết.',
    'Xem lời mời trong ứng dụng',
    'Hãy kiểm tra tên nhóm trước khi tham gia. Nếu ứng dụng không mở, hãy sao chép liên kết đã nhận và dán vào mục tham gia bằng liên kết mời trong thẻ nhóm. Lời mời này khác với lời mời dùng TestFlight.',
    'Lời mời chỉ dành cho một người. Vui lòng không chuyển tiếp liên kết.',
    'Quyền riêng tư'
  ]
}

function escapeText(text) {
  return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
}

export function invitationPage(template, lang) {
  const [title, info, invalid, open, help, notice, privacy] = copy[lang]
  const labels = { lang, dir: lang === 'ar' ? 'rtl' : 'ltr', name: appName(lang), title, info, invalid, open, help, notice, privacy }
  return template.replace(/{{(\w+)}}/g, (_, key) => escapeText(labels[key]))
}

export function privacyPage(template, lang) {
  const title = escapeText(appName(lang) + ' · ' + copy[lang].at(-1))
  return template.replace('<html lang="ja">', '<html lang="' + lang + '">')
    .replace(/<title>[^<]*<\/title>/, () => '<title>' + title + '</title>')
    .replace('<article id="' + lang + '"', '<article data-preferred id="' + lang + '"')
}
