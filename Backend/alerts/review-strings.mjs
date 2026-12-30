import { alertCopy } from './strings.mjs'

const keys = [
  "open", "help", "off", "setup", "code", "check", "wrong",
  "create", "createNote", "saved", "passkey", "denied", "stale", "expired", "error",
  "queue", "reason", "missing", "photo", "suspended", "prev", "next", "older", "olderNote",
  "restore", "delete", "suspend", "suspendDelete", "close", "also",
  "restoreNote", "deleteNote", "suspendNote", "suspendDeleteNote", "closeNote",
  "wait", "done", "empty", "stopNote",
  "abuse", "privacy", "spam", "other", "cancel", "lock",
]

const translations = {
  "ja": [
    "通報を確認", "パスキーで本人確認すると、通報された投稿と理由を確認できます。", "通報を確認するには、運営用のMacで登録コードを発行してから「もう一度試す」を押してください。", "初回だけ、運営用のMacに表示したコードを入力してください。", "登録コード（12桁）", "コードを確認", "コードが違います。Macに表示された12桁を確認してください。",
    "パスキーを登録", "通報の確認や投稿の削除には、ここで登録するパスキーを使います。", "登録できました。パスキーで通報を開いてください。", "本人確認ができませんでした。登録したパスキーでもう一度お試しください。", "このiPhoneでは通報を確認できません。通知の登録を確認してください。", "時間が経ったか、通報の状況が変わりました。もう一度開いてください。", "このコードは使えません。Macで新しいコードを発行してください。", "結果を確認できませんでした。通信状況を確認し、通報を開き直してください。",
    "確認待ち", "通報理由", "理由は削除されました", "お題（日本時間）", "この投稿者は利用停止中です。", "前へ", "次へ", "以前の通報", "パスキーで本人確認し、これより前の通報を開きます。",
    "再表示する", "投稿を削除", "投稿者の利用を停止", "削除して利用停止", "確認済みにする", "この投稿も削除する",
    "この投稿を匿名で再表示します。代表作には戻りません。", "サーバーからこの投稿と反応、通報を削除します。元には戻せません。投稿者のiPhoneの記録は残ります。", "この投稿者のすべての投稿を非掲載にし、同じIDでの投稿や反応を止めます。App Storeで確認済みの場合は、同じApple Accountでの再インストールや別の端末にも停止が適用されます。", "この投稿と反応、通報を削除します。元には戻せません。ほかの投稿も非掲載にし、同じIDでの投稿や反応を止めます。App Storeで確認済みの場合は、同じApple Accountでの再インストールや別の端末にも停止が適用されます。", "この投稿は非掲載のまま、通報を確認済みにします。",
    "確認しています…", "対応しました。", "確認待ちの通報はありません。", "通知を止めると、このiPhoneから通報を確認できなくなります。再開にはMacでの再登録が必要です。通知を止めますか？",
    "嫌がらせ・不適切な内容", "個人情報", "宣伝・スパム", "その他", "キャンセル", "閉じる"
  ],
  "en": [
    "Review reports", "Use your passkey to see reported posts and why they were reported.", "Generate a setup code on your Mac, then tap Try again to review reports.", "Enter the code shown on your Mac. You only need it for setup.", "12-digit setup code", "Check code", "That code didn’t match. Check the 12 digits on your Mac.",
    "Create a passkey", "You’ll use this passkey to review reports and take action on posts.", "Passkey saved. Use it to open your reports.", "We couldn’t verify you. Try again with your registered passkey.", "This iPhone can’t access reports. Check your alert registration.", "The session expired or the report changed. Open the reports again.", "This code no longer works. Generate a new one on your Mac.", "We couldn’t confirm the result. Check your connection and open the reports again.",
    "Pending reports", "Reason", "Reason removed", "Prompt (Japan time)", "This author is suspended.", "Previous", "Next", "Older reports", "Use your passkey to open older reports.",
    "Restore post", "Delete post", "Suspend author", "Delete and suspend", "Mark as reviewed", "Also delete this post",
    "Show this post again without a name. It won’t return to the author’s featured posts.", "Permanently delete this post, its reactions and reports from the server. The author’s iPhone keeps its own copy.", "Hide all posts by this author. They can no longer post or react using their current credentials. For verified downloads, the suspension also applies after reinstalling or switching devices with the same Apple Account.", "Permanently delete this post, its reactions and reports. Hide the author’s other posts and prevent posting and reacting with their current credentials. For verified downloads, the suspension also applies after reinstalling or switching devices with the same Apple Account.", "Keep this post hidden and mark the report as reviewed.",
    "Checking…", "Action completed.", "No reports to review.", "Stopping alerts also removes access to reports on this iPhone. You’ll need your Mac to set it up again. Stop alerts?",
    "Harassment or inappropriate content", "Personal information", "Advertising or spam", "Other", "Cancel", "Close"
  ],
  "ko": [
    "신고 확인", "패스키로 본인 확인을 하면 신고된 게시물과 신고 사유를 볼 수 있습니다.", "관리용 Mac에서 등록 코드를 발급한 후 다시 시도하세요.", "처음 한 번만 관리용 Mac에 표시된 코드를 입력하세요.", "등록 코드 12자리", "코드 확인", "코드가 일치하지 않습니다. Mac에 표시된 12자리를 확인하세요.",
    "패스키 등록", "신고를 확인하고 게시물을 처리할 때 이 패스키를 사용합니다.", "패스키가 등록되었습니다. 패스키로 신고를 확인하세요.", "본인 확인에 실패했습니다. 등록한 패스키로 다시 시도하세요.", "이 iPhone에서는 신고를 확인할 수 없습니다. 알림 등록 상태를 확인하세요.", "시간이 지났거나 신고 상태가 바뀌었습니다. 다시 열어 주세요.", "이 코드는 더 이상 사용할 수 없습니다. Mac에서 새 코드를 발급하세요.", "결과를 확인하지 못했습니다. 네트워크 연결을 확인하고 신고를 다시 열어 주세요.",
    "확인 대기 중", "신고 사유", "신고 사유가 삭제되었습니다", "사진 공개 일시(일본 시간)", "이 작성자는 이용이 정지되었습니다.", "이전", "다음", "이전 신고 보기", "패스키로 본인 확인 후 이전 신고를 엽니다.",
    "다시 표시", "게시물 삭제", "작성자 이용 정지", "삭제 및 이용 정지", "확인 완료", "이 게시물도 삭제",
    "게시물을 익명으로 다시 표시합니다. 대표작에는 다시 등록되지 않습니다.", "서버에서 이 게시물과 반응, 신고를 영구 삭제합니다. 작성자의 iPhone에 저장된 기록은 남습니다.", "이 작성자의 게시물을 모두 숨기고 현재 인증 정보로 게시하거나 반응하지 못하도록 합니다. App Store 확인을 마쳤다면 같은 Apple 계정으로 다시 설치하거나 기기를 바꿔도 이용 정지가 유지됩니다.", "이 게시물과 반응, 신고를 영구 삭제합니다. 다른 게시물도 숨기고 현재 인증 정보로 게시하거나 반응하지 못하도록 합니다. App Store 확인을 마쳤다면 같은 Apple 계정으로 다시 설치하거나 기기를 바꿔도 이용 정지가 유지됩니다.", "게시물을 숨긴 상태로 두고 신고를 확인 완료로 표시합니다.",
    "확인 중…", "처리했습니다.", "확인할 신고가 없습니다.", "알림을 끄면 이 iPhone에서 신고를 확인할 수 없습니다. 다시 설정하려면 Mac이 필요합니다. 알림을 끄시겠습니까?",
    "괴롭힘·부적절한 내용", "개인 정보", "광고·스팸", "기타", "취소", "닫기"
  ],
  "zh-Hans": [
    "查看举报", "使用通行密钥验证身份后，即可查看被举报的帖子和举报原因。", "请在管理用的 Mac 上生成注册码，然后重试。", "首次设置时，请输入 Mac 上显示的注册码。", "12 位注册码", "验证注册码", "注册码有误。请核对 Mac 上的 12 位数字。",
    "创建通行密钥", "查看举报和处理帖子时需要使用此通行密钥。", "通行密钥已保存。请使用它打开举报。", "无法验证身份。请使用已注册的通行密钥重试。", "这台 iPhone 无法查看举报。请检查通知注册状态。", "会话已过期或举报状态已变更。请重新打开。", "注册码已失效。请在 Mac 上重新生成。", "无法确认操作结果。请检查网络连接，然后重新打开举报。",
    "待处理的举报", "举报原因", "举报原因已删除", "题图发布时间（日本时间）", "该作者已被停用。", "上一条", "下一条", "更早的举报", "使用通行密钥验证身份后，查看更早的举报。",
    "恢复显示", "删除帖子", "停用作者", "删除并停用作者", "标记为已处理", "同时删除此帖子",
    "帖子将匿名恢复显示，不会重新加入代表作。", "从服务器永久删除此帖子、相关回应和举报。作者 iPhone 上的记录会保留。", "隐藏该作者的所有帖子，禁止其使用当前凭据发帖或回应。如已通过 App Store 验证，使用同一 Apple 账户重新安装或更换设备后，限制仍然有效。", "永久删除此帖子、相关回应和举报。隐藏该作者的其他帖子，并禁止其使用当前凭据发帖或回应。如已通过 App Store 验证，使用同一 Apple 账户重新安装或更换设备后，限制仍然有效。", "保持帖子隐藏，并将举报标记为已处理。",
    "正在确认…", "已处理。", "没有待处理的举报。", "停止通知后，这台 iPhone 也无法查看举报。恢复时需要在 Mac 上重新设置。要停止通知吗？",
    "骚扰或不当内容", "个人信息", "广告或垃圾信息", "其他", "取消", "关闭"
  ],
  "zh-Hant": [
    "查看檢舉", "使用通行密鑰驗證身分，即可查看遭檢舉的貼文和檢舉原因。", "請先在管理用的 Mac 產生註冊碼，然後再試一次。", "首次設定時，請輸入 Mac 上顯示的註冊碼。", "12 位數註冊碼", "驗證註冊碼", "註冊碼不符。請核對 Mac 上顯示的 12 位數字。",
    "建立通行密鑰", "查看檢舉和處理貼文時會用到這組通行密鑰。", "已儲存通行密鑰。請用它開啟檢舉。", "無法驗證身分。請用已註冊的通行密鑰再試一次。", "這部 iPhone 無法查看檢舉。請確認通知的註冊狀態。", "操作逾時或檢舉狀態已變更。請重新開啟。", "這組註冊碼已失效。請在 Mac 產生新的註冊碼。", "無法確認處理結果。請檢查網路連線並重新開啟檢舉。",
    "待處理的檢舉", "檢舉原因", "檢舉原因已刪除", "題目公布時間（日本時間）", "這位作者已遭停權。", "上一則", "下一則", "更早的檢舉", "使用通行密鑰驗證身分後，查看更早的檢舉。",
    "恢復顯示", "刪除貼文", "將作者停權", "刪除並停權", "標示為已處理", "一併刪除此貼文",
    "貼文會以匿名方式重新顯示，不會回到代表作。", "從伺服器永久刪除此貼文、相關回應及檢舉。作者 iPhone 上的紀錄會保留。", "隱藏這位作者的所有貼文，禁止對方使用目前的憑證發文或回應。如已通過 App Store 驗證，使用同一 Apple 帳號重新安裝或更換裝置後，停權仍然有效。", "永久刪除此貼文、相關回應及檢舉。隱藏這位作者的其他貼文，禁止對方使用目前的憑證發文或回應。如已通過 App Store 驗證，使用同一 Apple 帳號重新安裝或更換裝置後，停權仍然有效。", "繼續隱藏此貼文，並將檢舉標示為已處理。",
    "正在確認…", "已處理。", "沒有待處理的檢舉。", "停止通知後，這部 iPhone 也無法查看檢舉。若要恢復，須在 Mac 重新設定。要停止通知嗎？",
    "騷擾或不當內容", "個人資料", "廣告或垃圾訊息", "其他", "取消", "關閉"
  ],
  "es": [
    "Revisar denuncias", "Usa tu llave de acceso para consultar las publicaciones denunciadas y los motivos.", "Genera un código en tu Mac y vuelve a intentarlo.", "Introduce el código que aparece en tu Mac. Solo se necesita la primera vez.", "Código de 12 dígitos", "Comprobar código", "Código incorrecto. Comprueba los 12 dígitos en tu Mac.",
    "Crear llave de acceso", "Usarás esta llave para revisar denuncias y tomar medidas.", "Llave guardada. Úsala para abrir las denuncias.", "No se pudo verificar tu identidad. Prueba con la llave de acceso registrada.", "No tienes acceso a las denuncias en este iPhone. Comprueba el registro de los avisos.", "La sesión ha caducado o la denuncia ha cambiado. Abre de nuevo las denuncias.", "Este código ya no es válido. Genera otro en tu Mac.", "No se pudo confirmar el resultado. Comprueba la conexión y vuelve a abrir las denuncias.",
    "Denuncias pendientes", "Motivo", "Se ha eliminado el motivo", "Foto del reto (hora de Japón)", "Este autor está suspendido.", "Anterior", "Siguiente", "Denuncias anteriores", "Usa tu llave de acceso para ver las denuncias anteriores.",
    "Volver a mostrar", "Eliminar publicación", "Suspender al autor", "Eliminar y suspender", "Marcar como revisada", "Eliminar también esta publicación",
    "La publicación volverá a mostrarse sin nombre y no se incluirá entre las destacadas.", "Se eliminarán del servidor la publicación, sus reacciones y las denuncias. No se podrá deshacer. Se conservará la copia del iPhone del autor.", "Se ocultarán todas las publicaciones del autor. Con sus credenciales actuales ya no podrá publicar ni reaccionar. Si el App Store verificó la descarga, la suspensión sigue vigente al reinstalar o cambiar de dispositivo con la misma cuenta de Apple.", "Se eliminarán definitivamente esta publicación, sus reacciones y las denuncias. Se ocultarán las demás publicaciones del autor y se le impedirá publicar y reaccionar con sus credenciales actuales. Si el App Store verificó la descarga, la suspensión sigue vigente al reinstalar o cambiar de dispositivo con la misma cuenta de Apple.", "La publicación seguirá oculta y la denuncia se marcará como revisada.",
    "Comprobando…", "Acción realizada.", "No hay denuncias pendientes.", "Si desactivas los avisos, este iPhone perderá el acceso a las denuncias. Necesitarás el Mac para recuperarlo. ¿Desactivar los avisos?",
    "Acoso o contenido inapropiado", "Datos personales", "Publicidad o spam", "Otro motivo", "Cancelar", "Cerrar"
  ],
  "fr": [
    "Voir les signalements", "Utilisez votre clé d’accès pour voir les publications signalées et le motif du signalement.", "Générez un code sur votre Mac, puis réessayez.", "Lors de la première utilisation, saisissez le code affiché sur votre Mac.", "Code à 12 chiffres", "Vérifier le code", "Code incorrect. Vérifiez les 12 chiffres sur votre Mac.",
    "Créer une clé d’accès", "Cette clé vous permettra de consulter les signalements et d’intervenir sur les publications.", "Clé enregistrée. Utilisez-la pour ouvrir les signalements.", "Impossible de vérifier votre identité. Réessayez avec la clé d’accès enregistrée.", "Cet iPhone n’a pas accès aux signalements. Vérifiez l’activation des alertes.", "La session a expiré ou le signalement a changé. Rouvrez les signalements.", "Ce code n’est plus valide. Générez-en un autre sur votre Mac.", "Impossible de confirmer le résultat. Vérifiez votre connexion et rouvrez les signalements.",
    "Signalements en attente", "Motif", "Motif supprimé", "Photo du jour (heure du Japon)", "L’auteur fait déjà l’objet d’une suspension.", "Précédent", "Suivant", "Signalements précédents", "Utilisez votre clé d’accès pour voir les signalements précédents.",
    "Rétablir la publication", "Supprimer la publication", "Suspendre l’auteur", "Supprimer et suspendre", "Marquer comme traité", "Supprimer aussi cette publication",
    "La publication sera à nouveau visible, sans nom. Elle ne figurera plus parmi les publications mises en avant.", "La publication, les réactions et les signalements seront supprimés définitivement du serveur. La copie sur l’iPhone de l’auteur sera conservée.", "Toutes les publications de l’auteur seront masquées. Ses identifiants actuels ne lui permettront plus de publier ou de réagir. Pour un téléchargement vérifié par l’App Store, la suspension reste valable après réinstallation ou sur un autre appareil avec le même compte Apple.", "La publication, les réactions et les signalements seront supprimés définitivement. Les autres publications de l’auteur seront masquées. Ses identifiants actuels ne lui permettront plus de publier ou de réagir. Pour un téléchargement vérifié par l’App Store, la suspension reste valable après réinstallation ou sur un autre appareil avec le même compte Apple.", "La publication restera masquée et le signalement sera marqué comme traité.",
    "Vérification…", "Action effectuée.", "Aucun signalement en attente.", "Si vous désactivez les alertes, cet iPhone perdra l’accès aux signalements. Vous aurez besoin de votre Mac pour le rétablir. Désactiver les alertes ?",
    "Harcèlement ou contenu inapproprié", "Données personnelles", "Publicité ou spam", "Autre", "Annuler", "Fermer"
  ],
  "de": [
    "Meldungen prüfen", "Mit deinem Passkey siehst du die gemeldeten Beiträge und die Gründe für die Meldungen.", "Erstelle auf deinem Mac einen Code und versuche es erneut.", "Gib zur Einrichtung den Code ein, der auf deinem Mac angezeigt wird.", "12-stelliger Code", "Code prüfen", "Der Code stimmt nicht. Prüfe die 12 Ziffern auf deinem Mac.",
    "Passkey erstellen", "Mit diesem Passkey kannst du Meldungen prüfen und Beiträge verwalten.", "Passkey gespeichert. Öffne jetzt die Meldungen mit deinem Passkey.", "Bestätigung fehlgeschlagen. Versuche es mit dem registrierten Passkey erneut.", "Dieses iPhone hat keinen Zugriff auf Meldungen. Prüfe die Einrichtung der Benachrichtigungen.", "Die Sitzung ist abgelaufen oder die Meldung hat sich geändert. Öffne die Meldungen erneut.", "Der Code ist nicht mehr gültig. Erstelle einen neuen Code auf deinem Mac.", "Das Ergebnis konnte nicht bestätigt werden. Prüfe deine Verbindung und öffne die Meldungen erneut.",
    "Offene Meldungen", "Grund", "Grund entfernt", "Foto (japanische Zeit)", "Die Person ist bereits gesperrt.", "Zurück", "Weiter", "Ältere Meldungen", "Bestätige mit deinem Passkey, um ältere Meldungen zu öffnen.",
    "Wieder anzeigen", "Beitrag löschen", "Person sperren", "Löschen und sperren", "Als geprüft markieren", "Diesen Beitrag auch löschen",
    "Der Beitrag wird ohne Namen wieder angezeigt. Er wird nicht wieder hervorgehoben.", "Der Beitrag, die Reaktionen und die Meldungen werden endgültig vom Server gelöscht. Die Kopie auf dem iPhone der Person bleibt erhalten.", "Alle Beiträge dieser Person werden ausgeblendet. Mit ihren aktuellen Zugangsdaten kann sie keine Beiträge oder Reaktionen mehr veröffentlichen. Bei bestätigtem Download gilt die Sperre mit demselben Apple Account auch nach einer Neuinstallation oder einem Gerätewechsel.", "Der Beitrag, die Reaktionen und die Meldungen werden endgültig gelöscht. Alle weiteren Beiträge der Person werden ausgeblendet. Mit ihren aktuellen Zugangsdaten kann sie keine Beiträge oder Reaktionen mehr veröffentlichen. Bei bestätigtem Download gilt die Sperre mit demselben Apple Account auch nach einer Neuinstallation oder einem Gerätewechsel.", "Der Beitrag bleibt ausgeblendet. Die Meldung wird als geprüft markiert.",
    "Wird geprüft…", "Aktion abgeschlossen.", "Keine offenen Meldungen.", "Wenn du die Benachrichtigungen ausschaltest, verliert dieses iPhone den Zugriff auf Meldungen. Zur erneuten Einrichtung brauchst du deinen Mac. Ausschalten?",
    "Belästigung oder unpassende Inhalte", "Persönliche Daten", "Werbung oder Spam", "Sonstiges", "Abbrechen", "Schließen"
  ],
  "it": [
    "Esamina segnalazioni", "Usa la passkey per vedere i post segnalati e i motivi delle segnalazioni.", "Genera un codice sul Mac e riprova.", "Solo la prima volta, inserisci il codice visualizzato sul Mac.", "Codice a 12 cifre", "Verifica codice", "Codice errato. Controlla le 12 cifre sul Mac.",
    "Crea una passkey", "Userai questa passkey per esaminare le segnalazioni e intervenire sui post.", "Passkey salvata. Usala per aprire le segnalazioni.", "Non è stato possibile verificare la tua identità. Riprova con la passkey registrata.", "Questo iPhone non può accedere alle segnalazioni. Controlla la registrazione degli avvisi.", "La sessione è scaduta o la segnalazione è cambiata. Riapri le segnalazioni.", "Il codice non è più valido. Generane un altro sul Mac.", "Impossibile confermare il risultato. Controlla la connessione e riapri le segnalazioni.",
    "Segnalazioni in sospeso", "Motivo", "Motivo eliminato", "Foto (ora del Giappone)", "L’autore è già sospeso.", "Indietro", "Avanti", "Segnalazioni precedenti", "Usa la passkey per aprire le segnalazioni precedenti.",
    "Mostra di nuovo", "Elimina post", "Sospendi autore", "Elimina e sospendi", "Segna come esaminata", "Elimina anche questo post",
    "Il post sarà di nuovo visibile senza nome. Non tornerà tra i post in evidenza.", "Il post, le reazioni e le segnalazioni verranno eliminati definitivamente dal server. La copia sull’iPhone dell’autore rimarrà disponibile.", "Tutti i post dell’autore verranno nascosti. Con le credenziali attuali l’autore non potrà più pubblicare o reagire. Se il download è stato verificato, la sospensione resta valida dopo la reinstallazione o su un altro dispositivo con lo stesso Apple Account.", "Il post, le reazioni e le segnalazioni verranno eliminati definitivamente. Gli altri post saranno nascosti e l’autore non potrà più pubblicare o reagire con le credenziali attuali. Se il download è stato verificato, la sospensione resta valida dopo la reinstallazione o su un altro dispositivo con lo stesso Apple Account.", "Il post resterà nascosto e la segnalazione verrà contrassegnata come esaminata.",
    "Verifica in corso…", "Operazione completata.", "Nessuna segnalazione in sospeso.", "Disattivando gli avvisi, questo iPhone perderà l’accesso alle segnalazioni. Per ripristinarlo ti servirà il Mac. Disattivare gli avvisi?",
    "Molestie o contenuti inappropriati", "Dati personali", "Pubblicità o spam", "Altro", "Annulla", "Chiudi"
  ],
  "pt": [
    "Analisar denúncias", "Use sua chave de acesso para ver as publicações denunciadas e os motivos.", "Gere um código no Mac e tente novamente.", "Na primeira vez, digite o código exibido no Mac.", "Código de 12 dígitos", "Verificar código", "Código incorreto. Confira os 12 dígitos no Mac.",
    "Criar chave de acesso", "Você vai usar essa chave para analisar denúncias e tomar providências.", "Chave salva. Use-a para abrir as denúncias.", "Não foi possível verificar sua identidade. Tente novamente com a chave de acesso cadastrada.", "Este iPhone não tem acesso às denúncias. Confira o cadastro dos alertas.", "A sessão expirou ou a denúncia mudou. Abra as denúncias novamente.", "O código perdeu a validade. Gere outro no Mac.", "Não foi possível confirmar o resultado. Confira a conexão e abra as denúncias novamente.",
    "Denúncias pendentes", "Motivo", "Motivo removido", "Foto (horário do Japão)", "Este autor já está suspenso.", "Anterior", "Próxima", "Denúncias anteriores", "Use sua chave de acesso para abrir as denúncias anteriores.",
    "Voltar a exibir", "Excluir publicação", "Suspender autor", "Excluir e suspender", "Marcar como analisada", "Excluir também esta publicação",
    "A publicação voltará a aparecer sem o nome do autor e não voltará aos destaques.", "A publicação, as reações e as denúncias serão excluídas do servidor de forma permanente. A cópia no iPhone do autor será mantida.", "Todas as publicações do autor serão ocultadas. Ele não poderá mais publicar nem reagir com as credenciais atuais. Se o download foi verificado, a suspensão continua após reinstalar o app ou trocar de aparelho com a mesma Conta Apple.", "A publicação, as reações e as denúncias serão excluídas definitivamente. As outras publicações do autor serão ocultadas e ele não poderá mais publicar nem reagir com as credenciais atuais. Se o download foi verificado, a suspensão continua após reinstalar o app ou trocar de aparelho com a mesma Conta Apple.", "A publicação ficará oculta e a denúncia será marcada como analisada.",
    "Verificando…", "Ação concluída.", "Não há denúncias pendentes.", "Se desativar os alertas, este iPhone perderá o acesso às denúncias. Você precisará do Mac para recuperar o acesso. Desativar os alertas?",
    "Assédio ou conteúdo impróprio", "Dados pessoais", "Publicidade ou spam", "Outro motivo", "Cancelar", "Fechar"
  ],
  "ar": [
    "مراجعة البلاغات", "استخدم مفتاح المرور للاطّلاع على المنشورات المُبلّغ عنها وأسباب البلاغات.", "أنشئ رمزًا على جهاز Mac ثم أعد المحاولة.", "أدخل الرمز الظاهر على جهاز Mac. تحتاج إليه عند الإعداد لأول مرة فقط.", "رمز التسجيل المكوّن من 12 رقمًا", "تحقّق من الرمز", "الرمز غير صحيح. تحقّق من الأرقام الـ 12 الظاهرة على جهاز Mac.",
    "إنشاء مفتاح مرور", "ستستخدم مفتاح المرور هذا لمراجعة البلاغات واتخاذ إجراء بشأن المنشورات.", "تم حفظ مفتاح المرور. استخدمه لفتح البلاغات.", "تعذّر التحقق من هويتك. أعد المحاولة باستخدام مفتاح المرور المسجّل.", "لا يمكن الوصول إلى البلاغات من هذا الـ iPhone. تحقّق من تسجيل التنبيهات.", "انتهت الجلسة أو تغيّرت حالة البلاغ. افتح البلاغات من جديد.", "انتهت صلاحية الرمز. أنشئ رمزًا جديدًا على جهاز Mac.", "تعذّر تأكيد النتيجة. تحقّق من الاتصال وافتح البلاغات من جديد.",
    "بلاغات بانتظار المراجعة", "سبب البلاغ", "حُذف سبب البلاغ", "الصورة (بتوقيت اليابان)", "تم إيقاف هذا الناشر بالفعل.", "السابق", "التالي", "بلاغات أقدم", "استخدم مفتاح المرور لفتح البلاغات الأقدم.",
    "إعادة إظهار المنشور", "حذف المنشور", "إيقاف الناشر", "الحذف والإيقاف", "وضع علامة تمت المراجعة", "حذف هذا المنشور أيضًا",
    "سيظهر المنشور مجددًا دون اسم، ولن يعود إلى المنشورات المميّزة.", "سيُحذف المنشور وتفاعلاته والبلاغات المتعلقة به نهائيًا من الخادم. ستبقى النسخة المحفوظة على iPhone الخاص بالناشر.", "ستُخفى جميع منشورات هذا الناشر ولن يتمكن من النشر أو التفاعل باستخدام بيانات الاعتماد الحالية. إذا تم التحقق من التنزيل، يستمر الإيقاف عند إعادة التثبيت أو استخدام جهاز آخر بحساب Apple نفسه.", "سيُحذف المنشور وتفاعلاته وبلاغاته نهائيًا. ستُخفى بقية منشورات الناشر ولن يتمكن من النشر أو التفاعل باستخدام بيانات الاعتماد الحالية. إذا تم التحقق من التنزيل، يستمر الإيقاف عند إعادة التثبيت أو استخدام جهاز آخر بحساب Apple نفسه.", "سيبقى المنشور مخفيًا وسيُسجّل البلاغ على أنه تمت مراجعته.",
    "جارٍ التحقق…", "تم تنفيذ الإجراء.", "لا توجد بلاغات بانتظار المراجعة.", "عند إيقاف التنبيهات، سيفقد هذا الـ iPhone إمكانية الوصول إلى البلاغات. ستحتاج إلى جهاز Mac لإعادة الإعداد. هل تريد إيقاف التنبيهات؟",
    "مضايقة أو محتوى غير لائق", "معلومات شخصية", "إعلانات أو رسائل مزعجة", "أخرى", "إلغاء", "إغلاق"
  ],
  "id": [
    "Tinjau laporan", "Gunakan kunci sandi untuk melihat postingan yang dilaporkan dan alasannya.", "Buat kode di Mac, lalu coba lagi.", "Masukkan kode yang ditampilkan di Mac. Kode ini hanya diperlukan saat pengaturan awal.", "Kode pendaftaran 12 digit", "Periksa kode", "Kode tidak cocok. Periksa 12 digit yang ditampilkan di Mac.",
    "Buat kunci sandi", "Gunakan kunci sandi ini untuk meninjau laporan dan mengambil tindakan.", "Kunci sandi disimpan. Gunakan untuk membuka laporan.", "Identitas Anda tidak dapat diverifikasi. Coba lagi dengan kunci sandi yang terdaftar.", "iPhone ini tidak bisa mengakses laporan. Periksa pendaftaran pemberitahuan.", "Sesi berakhir atau status laporan berubah. Buka kembali laporan.", "Kode sudah tidak berlaku. Buat kode baru di Mac.", "Hasilnya belum dapat dipastikan. Periksa koneksi, lalu buka kembali laporan.",
    "Menunggu tinjauan", "Alasan laporan", "Alasan telah dihapus", "Foto (waktu Jepang)", "Penulis sudah ditangguhkan.", "Sebelumnya", "Berikutnya", "Laporan terdahulu", "Gunakan kunci sandi untuk membuka laporan terdahulu.",
    "Tampilkan kembali", "Hapus postingan", "Tangguhkan penulis", "Hapus dan tangguhkan", "Tandai sudah ditinjau", "Hapus juga postingan ini",
    "Postingan akan tampil kembali tanpa nama dan tidak akan kembali ke daftar unggulan.", "Postingan, reaksi, dan laporannya akan dihapus secara permanen dari server. Salinan di iPhone penulis tetap ada.", "Semua postingan penulis akan disembunyikan. Penulis tidak dapat lagi memposting atau memberikan reaksi dengan kredensial saat ini. Jika unduhan telah diverifikasi, penangguhan tetap berlaku setelah menginstal ulang atau berganti perangkat dengan Akun Apple yang sama.", "Postingan, reaksi, dan laporannya akan dihapus secara permanen. Postingan lain dari penulis ini akan disembunyikan dan penulis tidak dapat memposting atau bereaksi dengan kredensial saat ini. Jika unduhan telah diverifikasi, penangguhan tetap berlaku setelah menginstal ulang atau berganti perangkat dengan Akun Apple yang sama.", "Postingan tetap disembunyikan dan laporan ditandai sudah ditinjau.",
    "Memeriksa…", "Tindakan selesai.", "Tidak ada laporan yang perlu ditinjau.", "Jika pemberitahuan dimatikan, iPhone ini tidak dapat lagi mengakses laporan. Anda perlu Mac untuk mengaturnya kembali. Matikan pemberitahuan?",
    "Pelecehan atau konten tidak pantas", "Informasi pribadi", "Iklan atau spam", "Lainnya", "Batal", "Tutup"
  ],
  "th": [
    "ตรวจสอบรายงาน", "ใช้พาสคีย์เพื่อดูโพสต์ที่มีผู้รายงานและเหตุผล", "สร้างรหัสบน Mac แล้วลองอีกครั้ง", "ป้อนรหัสที่แสดงบน Mac ใช้รหัสนี้เฉพาะตอนตั้งค่าครั้งแรกเท่านั้น", "รหัสลงทะเบียน 12 หลัก", "ตรวจสอบรหัส", "รหัสไม่ถูกต้อง โปรดตรวจสอบตัวเลข 12 หลักบน Mac",
    "สร้างพาสคีย์", "คุณจะใช้พาสคีย์นี้เพื่อตรวจสอบรายงานและจัดการโพสต์", "บันทึกพาสคีย์แล้ว ใช้พาสคีย์เพื่อเปิดรายงาน", "ยืนยันตัวตนไม่ได้ โปรดลองอีกครั้งด้วยพาสคีย์ที่ลงทะเบียนไว้", "iPhone เครื่องนี้เข้าถึงรายงานไม่ได้ โปรดตรวจสอบการลงทะเบียนการแจ้งเตือน", "เซสชั่นหมดเวลาหรือสถานะรายงานเปลี่ยนไป โปรดเปิดรายงานอีกครั้ง", "รหัสนี้ใช้ไม่ได้แล้ว โปรดสร้างรหัสใหม่บน Mac", "ยังยืนยันผลไม่ได้ โปรดตรวจสอบการเชื่อมต่อแล้วเปิดรายงานอีกครั้ง",
    "รอตรวจสอบ", "เหตุผลที่รายงาน", "ลบเหตุผลแล้ว", "รูปโจทย์ (เวลาญี่ปุ่น)", "ผู้โพสต์รายนี้ถูกระงับการใช้งานอยู่", "ก่อนหน้า", "ถัดไป", "รายงานก่อนหน้า", "ใช้พาสคีย์เพื่อเปิดรายงานก่อนหน้า",
    "แสดงอีกครั้ง", "ลบโพสต์", "ระงับผู้โพสต์", "ลบและระงับผู้โพสต์", "ทำเครื่องหมายว่าตรวจแล้ว", "ลบโพสต์นี้ด้วย",
    "โพสต์จะแสดงอีกครั้งโดยไม่ระบุชื่อ และจะไม่กลับไปอยู่ในรายการผลงานเด่น", "โพสต์นี้ ปฏิกิริยา และรายงานจะถูกลบออกจากเซิร์ฟเวอร์อย่างถาวร สำเนาบน iPhone ของผู้โพสต์จะยังอยู่", "ระบบจะซ่อนทุกโพสต์ของผู้โพสต์รายนี้ และจะใช้ข้อมูลรับรองปัจจุบันเพื่อโพสต์หรือแสดงปฏิกิริยาไม่ได้อีก หากตรวจสอบการดาวน์โหลดแล้ว การระงับยังมีผลเมื่อติดตั้งใหม่หรือเปลี่ยนอุปกรณ์โดยใช้บัญชี Apple เดิม", "ระบบจะลบโพสต์นี้ ปฏิกิริยา และรายงานอย่างถาวร ซ่อนโพสต์อื่นของผู้โพสต์รายนี้ และระงับการโพสต์หรือแสดงปฏิกิริยาด้วยข้อมูลรับรองปัจจุบัน หากตรวจสอบการดาวน์โหลดแล้ว การระงับยังมีผลเมื่อติดตั้งใหม่หรือเปลี่ยนอุปกรณ์โดยใช้บัญชี Apple เดิม", "โพสต์จะยังถูกซ่อนไว้และระบบจะทำเครื่องหมายรายงานว่าตรวจแล้ว",
    "กำลังตรวจสอบ…", "ดำเนินการแล้ว", "ไม่มีรายงานที่รอตรวจสอบ", "หากปิดการแจ้งเตือน iPhone เครื่องนี้จะเข้าถึงรายงานไม่ได้ คุณจะต้องใช้ Mac เพื่อตั้งค่าใหม่ ปิดการแจ้งเตือนหรือไม่",
    "การคุกคามหรือเนื้อหาไม่เหมาะสม", "ข้อมูลส่วนบุคคล", "โฆษณาหรือสแปม", "อื่น ๆ", "ยกเลิก", "ปิด"
  ],
  "vi": [
    "Xem báo cáo", "Dùng mã khóa để xem bài viết bị báo cáo và lý do.", "Tạo mã trên máy Mac rồi thử lại.", "Nhập mã hiển thị trên máy Mac. Bạn chỉ cần làm việc này trong lần thiết lập đầu tiên.", "Mã đăng ký gồm 12 chữ số", "Kiểm tra mã", "Mã không khớp. Hãy kiểm tra 12 chữ số trên máy Mac.",
    "Tạo mã khóa", "Bạn sẽ dùng mã khóa này để xem báo cáo và xử lý bài viết.", "Đã lưu mã khóa. Hãy dùng mã khóa để mở báo cáo.", "Không thể xác minh danh tính. Hãy thử lại bằng mã khóa đã đăng ký.", "iPhone này không có quyền xem báo cáo. Hãy kiểm tra đăng ký thông báo.", "Phiên đã hết hạn hoặc báo cáo đã thay đổi. Hãy mở lại báo cáo.", "Mã này không còn hiệu lực. Hãy tạo mã mới trên máy Mac.", "Không thể xác nhận kết quả. Hãy kiểm tra kết nối rồi mở lại báo cáo.",
    "Chờ xem xét", "Lý do báo cáo", "Lý do đã bị xóa", "Ảnh đề bài (giờ Nhật Bản)", "Người đăng đã bị đình chỉ.", "Trước", "Tiếp", "Báo cáo cũ hơn", "Dùng mã khóa để mở các báo cáo cũ hơn.",
    "Hiển thị lại", "Xóa bài viết", "Đình chỉ người đăng", "Xóa và đình chỉ", "Đánh dấu đã xem xét", "Xóa cả bài viết này",
    "Bài viết sẽ hiển thị lại mà không có tên người đăng và sẽ không trở lại mục nổi bật.", "Xóa vĩnh viễn bài viết, các lượt tương tác và báo cáo liên quan khỏi máy chủ. Bản lưu trên iPhone của người đăng vẫn còn.", "Ẩn tất cả bài viết của người này. Người đăng sẽ không thể đăng bài hoặc tương tác bằng thông tin xác thực hiện tại. Nếu đã xác minh lượt tải, lệnh đình chỉ vẫn có hiệu lực khi cài lại hoặc đổi thiết bị với cùng Tài khoản Apple.", "Xóa vĩnh viễn bài viết, lượt tương tác và báo cáo liên quan. Ẩn các bài viết khác của người này và chặn việc đăng bài, tương tác bằng thông tin xác thực hiện tại. Nếu đã xác minh lượt tải, lệnh đình chỉ vẫn có hiệu lực khi cài lại hoặc đổi thiết bị với cùng Tài khoản Apple.", "Tiếp tục ẩn bài viết và đánh dấu báo cáo là đã xem xét.",
    "Đang kiểm tra…", "Đã xử lý.", "Không có báo cáo nào cần xem xét.", "Khi tắt thông báo, iPhone này cũng sẽ mất quyền xem báo cáo. Bạn sẽ cần máy Mac để thiết lập lại. Tắt thông báo?",
    "Quấy rối hoặc nội dung không phù hợp", "Thông tin cá nhân", "Quảng cáo hoặc thư rác", "Khác", "Hủy", "Đóng"
  ],
}

export function reviewCopy(lang) {
  const values = translations[lang]
  if (values.length !== keys.length) throw new Error('Missing review label')
  const { retry, slow } = alertCopy(lang)
  return { retry, slow, ...Object.fromEntries(keys.map((key, i) => [key, values[i]])) }
}
