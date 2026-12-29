# 365日分のお題の制作記録

最初の64枚は[従来の制作記録](Topics.md)の写真と順番を維持した。第65回から第730回までの写真は、内蔵の imagegen で4場面ずつ生成した。下の各行は左上、右上、左下、右下の順。採用した画像の番号はファイル名の scene- に続く数字で、公開順と読み上げ用の説明は [Deck.swift](../Hitokoto/Domain/Deck.swift) にある。

## 選別と公開順

170組680場面から666枚を採用した。小さな画面で状況が伝わりにくい場面や大きなハサミのある場面など14枚を外した。各場面を境界の内側で切り出し、JPEGで保存した。季節の行事に合わせて節分、桜、夏祭り、ハロウィーン、クリスマスの写真を置き、同じ動物や小道具が続かないようにした。同じ題材を別の場所や登場人物で撮った構図もある。

日本時間の2026年12月27日朝から2027年12月26日夕方まで、毎日9時と18時に1枚ずつ開く。最初の追加分は2027年1月28日朝の第65回。366日目以降は従来どおり、一巡するたびに開始位置を14枚ずらす。写真の追加は配信済みのアプリには反映されない。旧版は第65回から違う写真を表示するため、第65回より前にアップデートが必要。通知を使っている場合は、更新後にアプリを開いて予約の更新を行う。

## 同梱形式

ビルド8からは730枚をWebPで同梱する。ビルド7のJPEGを元に、libwebp 1.6.0 の `cwebp -q 75 -m 4` で解像度を変えずに変換した。全ファイルの合計は91,442,673バイトから31,213,110バイトに減った（65.9%減）。これは写真だけの値で、アプリのダウンロード容量とは異なる。

写真の番号、公開順、12言語の説明は従来どおり。表示と共有には同梱したWebPを使う。通知を予約するときだけ、端末内で対象の写真をJPEGに変換して添付する。閲覧時の通信、サーバー側の保存量、公開APIに変更はない。

## JPEG版の検証

2026年12月29日、iPhone 16（iOS 27.0）のシミュレーターでお題、記録、共有リンクのテスト22件が通過した。先頭64回の順番、初回の一巡と再挑戦の境界、730枚の読み込みと画像データの重複、12言語の説明の有無と重複、通知の添付を検査した。Debug版の同梱JPEGは全件が制作時のファイルと一致した。実機での通知表示、読み上げ、配布版は未確認。


## 共通指示

Use case: photorealistic-natural. A single landscape 4:3 contact sheet at highest resolution, EXACTLY FOUR DIFFERENT edge-to-edge realistic professional photographs aligned precisely as 2 columns x 2 rows. Four equal quadrants cut at the midpoint of each axis, no spacing, borders or separators. Each is a separate 4:3 horizontal photo for a Japanese caption game. Candid, one quietly absurd detail, readable expressions, vivid natural lighting, authentic textures, sharp focus, varied composition, subjects large within central 75%. Humans are fictional fully clothed Japanese adults. No signs, text, logos, labels or numbers anywhere. No drawings or cartoons.

### 1 組目

- scene-72　TOP LEFT: Snowy owl peeking out of a red mailbox in snow.
- scene-128　TOP RIGHT: Elderly gentleman in a tux presenting a snowball on a silver tray.
- scene-74　BOTTOM LEFT: Shiba dog wrapped in an impossibly long red scarf.
- scene-102　BOTTOM RIGHT: Young female skier in goggles carrying a tropical pineapple, snow peaks.

### 2 組目

- scene-88　TOP LEFT: Goat peering into an empty ski boot.
- scene-78　TOP RIGHT: Office man in a suit on a park bench beside a snowman also wearing a tie.
- scene-94　BOTTOM LEFT: Raccoon with a hot water bottle on a bed.
- scene-168　BOTTOM RIGHT: Baker in white holding a bread loaf shaped like a mitten.

### 3 組目

- scene-82　TOP LEFT: White rabbit nose to nose with a miniature snow rabbit.
- scene-108　TOP RIGHT: Grandmother in a puffy jacket using a magnifier to inspect an icicle.
- scene-98　BOTTOM LEFT: Penguin standing on a bright red sled.
- scene-134　BOTTOM RIGHT: Waiter in a snowy field pouring tea for a snowman.

### 4 組目

- scene-112　TOP LEFT: Fox listening closely to an old radio in snow.
- scene-704　TOP RIGHT: Young adult woman with a stack of knitted wool hats all on her head.
- scene-120　BOTTOM LEFT: Two seals balancing their chins on a single chunk of ice.
- scene-142　BOTTOM RIGHT: Japanese chef scrutinising a giant daikon radish with legs.

### 5 組目

- scene-621　TOP LEFT: White rabbit surrounded by dozens of round bright orange pumpkins, in a softly lit library, staring into camera.
- scene-265　TOP RIGHT: Woman in a hat at a shiny grand piano keyboard as if about to play, in a boardroom with night city view, eager anticipation.
- scene-617　BOTTOM LEFT: Shiba Inu behind a mountain of fluffy freshly folded white towels, in a modern art studio, utter confusion.
- scene-266　BOTTOM RIGHT: Man in a suit looking intently at a little red toy train circling on tracks, in a rustic seaside fishing village, eyes shut in bliss.

### 6 組目

- scene-398　TOP LEFT: Red panda under a very small striped parasol, wide angle, on a sunny veranda with lush greenery, head tilted curiously.
- scene-174　TOP RIGHT: Woman in an apron looking across a field of tiny blue and white origami cranes, in a sunny tatami room, startled expression.
- scene-598　BOTTOM LEFT: Goat studying a tiny cactus on a chessboard, on a sunny veranda with lush greenery, head tilted curiously.
- scene-693　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape sitting in the middle of a circle of alarm clocks with blank faces, in a boardroom with night city view, eager anticipation.

### 7 組目

- scene-619　TOP LEFT: Ginger cat leaning out from between red velvet stage curtains, in a colorful party hall, head tilted curiously.
- scene-161　TOP RIGHT: Gray-haired woman with a small blue butterfly resting on the nose, on a quiet railway platform, unimpressed gaze.
- scene-89　BOTTOM LEFT: Tortoise leaning close to a small silver service bell, waiting, on a wooden stage under a spotlight, utter confusion.
- scene-106　BOTTOM RIGHT: Woman in a kimono staring at a giant red heart-shaped chocolate in an open box, in a recording studio, unimpressed gaze.

### 8 組目

- scene-680　TOP LEFT: Penguin eagerly peering around a row of bowling pins, on a white sandy beach, eyes shut in bliss.
- scene-241　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor behind a line of tiny green bonsai trees, in a modern art studio, utter confusion.
- scene-286　BOTTOM LEFT: Giant panda looking at a single carrot on a lavish silver serving tray, in a brightly lit supermarket, staring into camera.
- scene-343　BOTTOM RIGHT: Gray-haired man looking up at a tower of bamboo steamers, at the foot of Mount Fuji, a look of complete pride.

### 9 組目

- scene-376　TOP LEFT: Meerkat surrounded by dozens of fluffy yellow chicks, in a recording studio, unimpressed gaze.
- scene-722　TOP RIGHT: Woman in a yellow raincoat spying on a pink flamingo lawn ornament, in a train compartment, serious expression.
- scene-691　BOTTOM LEFT: Otter facing an ornate open treasure chest full of potatoes, in a boardroom with night city view, eager anticipation.
- scene-79　BOTTOM RIGHT: Man in a suit facing a neat row of miniature traffic cones, on a white sandy beach, eyes shut in bliss.

### 10 組目

- scene-418　TOP LEFT: Polar bear standing proudly next to a sandcastle with a tiny plain red flag, in warm golden daylight, eager anticipation.
- scene-725　TOP RIGHT: Woman in red looking up at a bouquet of many floating red balloons, in a greenhouse, eyes wide open.
- scene-558　BOTTOM LEFT: Corgi under a shower of large colorful confetti looking up surprised, on a rooftop at sunset, serious expression.
- scene-705　BOTTOM RIGHT: Man in work clothes at a large polished drum set, caught mid-rehearsal, in a sunny tatami room, startled expression.

### 11 組目

- scene-135　TOP LEFT: Red panda behind a neat row of bright rainbow colored pencils, on a quiet railway platform, unimpressed gaze.
- scene-583　TOP RIGHT: Chef in a white hat looking straight into the mouth of a massive tuba, in a colorful party hall, head tilted curiously.
- scene-495　BOTTOM LEFT: Tortoise nose nearly touching a small windup tin robot, on a wooden stage under a spotlight, utter confusion.
- scene-638　BOTTOM RIGHT: Man with glasses peering over an enormous mountain of spaghetti, in a locker room, startled expression.

### 12 組目

- scene-283　TOP LEFT: Hedgehog visiting a gallery studying a framed painting of a fried egg, in warm golden daylight, eyes wide open.
- 見送り　TOP RIGHT: Stage magician with a tall black top hat and a cape leaning close to a tiny house of cards trembling on the table, in a greenhouse, eyes wide open.
- scene-454　BOTTOM LEFT: White rabbit gazing at a raw white egg in an elaborate gold crown, in an abandoned retro diner, wistful sideways glance.
- scene-522　BOTTOM RIGHT: Edo samurai with topknot in traditional robes, no weapons looking closely at a very tall soft serve ice cream, in a cozy retro kitchen, wistful sideways glance.

### 13 組目

- scene-214　TOP LEFT: Squirrel face peeking through a gigantic glazed donut hole, in an abandoned retro diner, wistful sideways glance.
- scene-618　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings next to a grand bouquet of broccoli in wrapping paper, at the foot of Mount Fuji, a look of complete pride.
- scene-471　BOTTOM LEFT: Owl in a warmly lit cinema facing a giant popcorn bucket, in warm golden daylight, wistful sideways glance.
- scene-377　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil facing a very small desktop fan, windblown, in a softly lit library, staring into camera.

### 14 組目

- scene-534　TOP LEFT: Goat gazing at a very tall stack of pancakes with dripping butter, in a sunny tatami room, startled expression.
- scene-673　TOP RIGHT: Bearded man peeking from behind a huge colorful pile of presents, on a white sandy beach, eyes shut in bliss.
- scene-152　BOTTOM LEFT: Ginger cat meeting a tiny yellow duckling beak to nose, in a greenhouse, eyes wide open.
- scene-197　BOTTOM RIGHT: Woman in a kimono looking up at a tower of teacups far taller than the subject, in the middle of a baseball stadium, sleepy expression.

### 15 組目

- scene-447　TOP LEFT: Tortoise listening to a very old gramophone with a huge brass horn, inside a luxury airplane cabin, eager anticipation.
- scene-169　TOP RIGHT: Chef in a white hat standing next to a shiny disco ball, flecks of reflected light, in a rustic seaside fishing village, eyes shut in bliss.
- scene-481　BOTTOM LEFT: Alpaca studying a large white jigsaw puzzle missing just one piece, in a train compartment, serious expression.
- scene-555　BOTTOM RIGHT: Woman in an apron next to a heap of red apples with a lone green apple on top, in a brightly lit supermarket, staring into camera.

### 16 組目

- scene-587　TOP LEFT: Otter looking up through a big pink inflatable swim ring, in a cozy retro kitchen, wistful sideways glance.
- scene-173　TOP RIGHT: Woman in red gazing at a bright gold trophy filled with popcorn, on a white sandy beach, eyes shut in bliss.
- scene-394　BOTTOM LEFT: Squirrel face very close to an ancient rotary dial telephone, in a locker room, startled expression.
- scene-609　BOTTOM RIGHT: Woman in a yellow raincoat staring at a bright red boxing glove on a silk cushion, in front of a crowd of applauding fully clothed adults, a look of complete pride.

### 17 組目

- 見送り　TOP LEFT: Penguin examining a plump ripe watermelon wearing dark sunglasses, in a brightly lit supermarket, staring into camera.
- scene-238　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings looking down into a miniature dollhouse, on a wooden stage under a spotlight, utter confusion.
- scene-362　BOTTOM LEFT: White rabbit gazing closely at a small snail perched on a leaf, on a rooftop at sunset, serious expression.
- scene-295　BOTTOM RIGHT: Man in a straw hat emerging from behind a newspaper made of completely blank paper, in a serene bamboo garden, eyes wide open.

### 18 組目

- scene-178　TOP LEFT: Capybara at a white wedding table next to a lone plate of sushi, in warm golden daylight, head tilted curiously.
- scene-480　TOP RIGHT: Man in a suit peeking out between two enormous sunflowers, in a greenhouse, eyes wide open.
- scene-665　BOTTOM LEFT: Golden retriever at a press conference confronted with dozens of microphones, in an abandoned retro diner, wistful sideways glance.
- scene-193　BOTTOM RIGHT: Man in a tuxedo behind a huge pile of bright yellow lemons, in the middle of a baseball stadium, sleepy expression.

### 19 組目

- scene-393　TOP LEFT: Meerkat gazing up at a red paper airplane suspended midair, in front of a crowd of applauding fully clothed adults, a look of complete pride.
- scene-423　TOP RIGHT: Woman in a lab coat next to an open suitcase stuffed with tennis balls, on a quiet railway platform, unimpressed gaze.
- scene-329　BOTTOM LEFT: Fox amid a crowd of teddy bears of different sizes, in a sunny tatami room, startled expression.
- scene-144　BOTTOM RIGHT: Woman in a hat staring at a tiny yellow toy submarine in a big glass bowl of water, in a colorful party hall, head tilted curiously.

### 20 組目

- scene-252　TOP LEFT: Hamster with a single soap bubble hanging right in front of the nose, at the foot of Mount Fuji, a look of complete pride.
- scene-143　TOP RIGHT: Gray-haired woman behind a neat line of tiny yellow toy ducks, in a modern art studio, utter confusion.
- scene-378　BOTTOM LEFT: Duck in front of the screen of a vintage box television showing only static, inside a luxury airplane cabin, eager anticipation.
- scene-670　BOTTOM RIGHT: Chef in a white hat at a Japanese tea table facing a giant triangular rice ball, in a glamorous hotel lobby, sleepy expression.

### 21 組目

- scene-302　TOP LEFT: Hedgehog peering around a large antique globe, secretive, in a recording studio, unimpressed gaze.
- scene-640　TOP RIGHT: Woman with glasses next to a little red wagon carrying a huge cabbage, on a wooden stage under a spotlight, utter confusion.
- scene-351　BOTTOM LEFT: Otter confronted with a big white cake with just one unlit candle, in a glamorous hotel lobby, sleepy expression.
- scene-531　BOTTOM RIGHT: Woman in a kimono staring at a huge pink piggy bank at eye level, in a serene bamboo garden, eyes wide open.

### 22 組目

- scene-324　TOP LEFT: Sheep gazing at a giant yellow rubber boot full of flowers, in a colorful party hall, head tilted curiously.
- scene-559　TOP RIGHT: Man in a suit gazing into a vintage camera on a tripod, in a softly lit library, staring into camera.
- scene-342　BOTTOM LEFT: Ginger cat watching a bright yellow banana on a pristine white pillow, in a train compartment, serious expression.
- scene-461　BOTTOM RIGHT: Man in work clothes waiting at the goal of a toy car race on the floor, in a rustic seaside fishing village, eyes shut in bliss.

### 23 組目

- scene-81　TOP LEFT: Squirrel studying a fragile tower of wooden blocks, in the middle of a baseball stadium, sleepy expression.
- scene-75　TOP RIGHT: Man in a straw hat in a laundromat gazing inside a big glass washer with only one red sock, in warm golden daylight, startled expression.
- scene-724　BOTTOM LEFT: Golden retriever peering past a sandwich with far too many layers, in front of a crowd of applauding fully clothed adults, a look of complete pride.
- scene-482　BOTTOM RIGHT: Woman in a lab coat seated on a throne of rich red velvet, looking to one side, in a glamorous hotel lobby, sleepy expression.

### 24 組目

- scene-577　TOP LEFT: Hamster staring at a large round mirror ball on a green putting green, in warm golden daylight, wistful sideways glance.
- 見送り　TOP RIGHT: Stage magician with a tall black top hat and a cape next to a huge pair of scissors and a single green chive, in a train compartment, serious expression.
- scene-368　BOTTOM LEFT: Raccoon at the net of a ping pong table with a pyramid of balls, on a rooftop at sunset, serious expression.
- scene-157　BOTTOM RIGHT: Man in blue facing a very large round aquarium with one tiny goldfish, at the foot of Mount Fuji, a look of complete pride.

### 25 組目

- scene-237　TOP LEFT: Fox seated on a throne of rich red velvet, looking to one side, at the foot of Mount Fuji, eyes shut in bliss.
- scene-508　TOP RIGHT: Woman in a yellow raincoat leaning out from between red velvet stage curtains, in a serene bamboo garden, sleepy expression.
- scene-208　BOTTOM LEFT: Red panda behind a neat line of tiny yellow toy ducks, in an abandoned retro diner, staring into camera.
- scene-681　BOTTOM RIGHT: Woman in red under a very small striped parasol, wide angle, in a greenhouse, sleepy expression.

### 26 組目

- scene-417　TOP LEFT: Owl meeting a tiny yellow duckling beak to nose, in a rustic seaside fishing village, a look of complete pride.
- scene-370　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings facing an ornate open treasure chest full of potatoes, on a quiet railway platform, head tilted curiously.
- scene-250　BOTTOM LEFT: Goat peering over an enormous mountain of spaghetti, in a brightly lit supermarket, wistful sideways glance.
- scene-727　BOTTOM RIGHT: Chef in a white hat peeking out between two enormous sunflowers, in a rustic seaside fishing village, a look of complete pride.

### 27 組目

- scene-723　TOP LEFT: White cat facing a very small desktop fan, windblown, inside a luxury airplane cabin, serious expression.
- scene-676　TOP RIGHT: Woman with glasses leaning close to a small silver service bell, waiting, in a cozy retro kitchen, staring into camera.
- scene-603　BOTTOM LEFT: Hedgehog with a small blue butterfly resting on the nose, in the middle of a baseball stadium, eyes wide open.
- scene-567　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil peering around a large antique globe, secretive, in a glamorous hotel lobby, eyes wide open.

### 28 組目

- scene-632　TOP LEFT: Raccoon with a single soap bubble hanging right in front of the nose, in a modern art studio, startled expression.
- scene-360　TOP RIGHT: Gray-haired man staring at a huge pink piggy bank at eye level, on a white sandy beach, a look of complete pride.
- scene-692　BOTTOM LEFT: Meerkat next to a grand bouquet of broccoli in wrapping paper, in a modern art studio, startled expression.
- scene-140　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape listening to a very old gramophone with a huge brass horn, in a recording studio, head tilted curiously.

### 29 組目

- scene-422　TOP LEFT: Shiba Inu under a shower of large colorful confetti looking up surprised, in a colorful party hall, unimpressed gaze.
- scene-494　TOP RIGHT: Man in a tuxedo at a large polished drum set, caught mid-rehearsal, in a softly lit library, wistful sideways glance.
- scene-403　BOTTOM LEFT: Sheep looking up at a tower of bamboo steamers, in a modern art studio, startled expression.
- scene-326　BOTTOM RIGHT: Man in blue at a Japanese tea table facing a giant triangular rice ball, at the foot of Mount Fuji, eyes shut in bliss.

### 30 組目

- scene-262　TOP LEFT: Golden retriever standing next to a shiny disco ball, flecks of reflected light, in a sunny tatami room, utter confusion.
- scene-718　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons gazing at a raw white egg in an elaborate gold crown, on a rooftop at sunset, eager anticipation.
- scene-145　BOTTOM LEFT: Otter watching a bright yellow banana on a pristine white pillow, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-347　BOTTOM RIGHT: Woman in red sitting in the middle of a circle of alarm clocks with blank faces, on a quiet railway platform, head tilted curiously.

### 31 組目

- scene-175　TOP LEFT: Hedgehog surrounded by dozens of fluffy yellow chicks, in a glamorous hotel lobby, eyes wide open.
- scene-254　TOP RIGHT: Woman with glasses looking closely at a very tall soft serve ice cream, in a train compartment, eager anticipation.
- scene-86　BOTTOM LEFT: Duck looking across a field of tiny blue and white origami cranes, in a softly lit library, wistful sideways glance.
- scene-547　BOTTOM RIGHT: Woman in a lab coat facing a neat row of miniature traffic cones, in a locker room, utter confusion.

### 32 組目

- scene-581　TOP LEFT: Giant panda standing proudly next to a sandcastle with a tiny plain red flag, in pale winter light, head tilted curiously.
- scene-259　TOP RIGHT: Chef in a white hat behind a neat row of bright rainbow colored pencils, in the middle of a baseball stadium, eyes wide open.
- scene-245　BOTTOM LEFT: Polar bear gazing at a bright gold trophy filled with popcorn, in a locker room, utter confusion.
- scene-126　BOTTOM RIGHT: Bearded man behind a huge pile of bright yellow lemons, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.

### 33 組目

- scene-185　TOP LEFT: Raccoon studying a large white jigsaw puzzle missing just one piece, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-206　TOP RIGHT: Woman in an apron staring at a giant red heart-shaped chocolate in an open box, in a glamorous hotel lobby, eyes wide open.
- scene-344　BOTTOM LEFT: Owl visiting a gallery studying a framed painting of a fried egg, in pale winter light, a look of complete pride.
- scene-375　BOTTOM RIGHT: Edo samurai with topknot in traditional robes, no weapons surrounded by dozens of round bright orange pumpkins, inside a luxury airplane cabin, serious expression.

### 34 組目

- scene-371　TOP LEFT: Hamster studying a tiny cactus on a chessboard, in a greenhouse, sleepy expression.
- scene-276　TOP RIGHT: Gray-haired man looking straight into the mouth of a massive tuba, in a serene bamboo garden, sleepy expression.
- scene-477　BOTTOM LEFT: Sheep looking up at a tower of teacups far taller than the subject, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.
- scene-148　BOTTOM RIGHT: Man with glasses emerging from behind a newspaper made of completely blank paper, on a white sandy beach, a look of complete pride.

### 35 組目

- scene-192　TOP LEFT: Goat staring at a bright red boxing glove on a silk cushion, on a wooden stage under a spotlight, startled expression.
- scene-405　TOP RIGHT: Man in work clothes nose nearly touching a small windup tin robot, in a cozy retro kitchen, staring into camera.
- scene-712　BOTTOM LEFT: Squirrel behind a line of tiny green bonsai trees, in an abandoned retro diner, staring into camera.
- 見送り　BOTTOM RIGHT: Man in blue next to a huge pair of scissors and a single green chive, on a sunny veranda with lush greenery, unimpressed gaze.

### 36 組目

- scene-719　TOP LEFT: Otter in a warmly lit cinema facing a giant popcorn bucket, in pale winter light, eager anticipation.
- scene-249　TOP RIGHT: Woman in a lab coat waiting at the goal of a toy car race on the floor, in a sunny tatami room, utter confusion.
- scene-610　BOTTOM LEFT: Penguin looking at a single carrot on a lavish silver serving tray, in a boardroom with night city view, serious expression.
- scene-475　BOTTOM RIGHT: Man in a tuxedo studying a fragile tower of wooden blocks, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.

### 37 組目

- scene-160　TOP LEFT: Owl leaning close to a tiny house of cards trembling on the table, in a rustic seaside fishing village, a look of complete pride.
- scene-158　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons looking up at a bouquet of many floating red balloons, in a rustic seaside fishing village, a look of complete pride.
- scene-275　BOTTOM LEFT: Red panda eagerly peering around a row of bowling pins, in a locker room, utter confusion.
- scene-232　BOTTOM RIGHT: Woman in a suit at the net of a ping pong table with a pyramid of balls, in a colorful party hall, unimpressed gaze.

### 38 組目

- scene-234　TOP LEFT: Capybara in a laundromat gazing inside a big glass washer with only one red sock, in pale winter light, wistful sideways glance.
- scene-311　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings next to a little red wagon carrying a huge cabbage, in a cozy retro kitchen, staring into camera.
- scene-430　BOTTOM LEFT: Golden retriever gazing into a vintage camera on a tripod, inside a luxury airplane cabin, serious expression.
- scene-699　BOTTOM RIGHT: Woman with glasses gazing at a giant yellow rubber boot full of flowers, in a serene bamboo garden, sleepy expression.

### 39 組目

- scene-213　TOP LEFT: Meerkat gazing at a very tall stack of pancakes with dripping butter, in a softly lit library, wistful sideways glance.
- scene-113　TOP RIGHT: Man in a straw hat face peeking through a gigantic glazed donut hole, on a rooftop at sunset, eager anticipation.
- scene-652　BOTTOM LEFT: Corgi next to an open suitcase stuffed with tennis balls, in the middle of a baseball stadium, eyes wide open.
- scene-340　BOTTOM RIGHT: Astronaut in a plain white unmarked space suit with reflective visor staring at a large round mirror ball on a green putting green, in pale winter light, eager anticipation.

### 40 組目

- scene-365　TOP LEFT: Squirrel next to a heap of red apples with a lone green apple on top, in a boardroom with night city view, serious expression.
- scene-379　TOP RIGHT: Man in a tuxedo spying on a pink flamingo lawn ornament, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-662　BOTTOM LEFT: Goat in front of the screen of a vintage box television showing only static, in a recording studio, head tilted curiously.
- scene-322　BOTTOM RIGHT: Chef in a white hat at a press conference confronted with dozens of microphones, on a rooftop at sunset, eager anticipation.

### 41 組目

- scene-582　TOP LEFT: Shiba Inu confronted with a big white cake with just one unlit candle, at the foot of Mount Fuji, eyes shut in bliss.
- scene-269　TOP RIGHT: Adult bride in a modest white wedding gown and veil amid a crowd of teddy bears of different sizes, in a softly lit library, wistful sideways glance.
- scene-414　BOTTOM LEFT: Raccoon at a shiny grand piano keyboard as if about to play, on a quiet railway platform, head tilted curiously.
- scene-525　BOTTOM RIGHT: Gray-haired man peeking from behind a huge colorful pile of presents, in a locker room, utter confusion.

### 42 組目

- scene-706　TOP LEFT: Duck behind a mountain of fluffy freshly folded white towels, in an abandoned retro diner, staring into camera.
- scene-702　TOP RIGHT: Bearded man looking intently at a little red toy train circling on tracks, in a sunny tatami room, utter confusion.
- scene-511　BOTTOM LEFT: Hamster looking down into a miniature dollhouse, in a cozy retro kitchen, staring into camera.
- scene-536　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape facing a very large round aquarium with one tiny goldfish, in a modern art studio, startled expression.

### 43 組目

- scene-319　TOP LEFT: Red panda at a white wedding table next to a lone plate of sushi, in pale winter light, sleepy expression.
- scene-438　TOP RIGHT: Woman in a suit looking up through a big pink inflatable swim ring, in a train compartment, eager anticipation.
- scene-696　BOTTOM LEFT: Capybara gazing closely at a small snail perched on a leaf, in a colorful party hall, unimpressed gaze.
- scene-278　BOTTOM RIGHT: Man in a straw hat face very close to an ancient rotary dial telephone, in a brightly lit supermarket, wistful sideways glance.

### 44 組目

- scene-462　TOP LEFT: White cat examining a plump ripe watermelon wearing dark sunglasses, in a boardroom with night city view, serious expression.
- scene-663　TOP RIGHT: Man with glasses peering past a sandwich with far too many layers, on a wooden stage under a spotlight, startled expression.
- scene-196　BOTTOM LEFT: Squirrel staring at a tiny yellow toy submarine in a big glass bowl of water, in a serene bamboo garden, sleepy expression.
- scene-446　BOTTOM RIGHT: Woman in a hat gazing up at a red paper airplane suspended midair, on a wooden stage under a spotlight, startled expression.

### 45 組目

- scene-255　TOP LEFT: Shiba Inu nose nearly touching a small windup tin robot, in a train compartment, serious expression.
- scene-657　TOP RIGHT: Woman in a yellow raincoat examining a plump ripe watermelon wearing dark sunglasses, on a quiet railway platform, unimpressed gaze.
- scene-634　BOTTOM LEFT: Duck looking up at a bouquet of many floating red balloons, in a sunny tatami room, startled expression.
- scene-408　BOTTOM RIGHT: Woman in a kimono gazing at a very tall stack of pancakes with dripping butter, inside a luxury airplane cabin, eager anticipation.

### 46 組目

- scene-296　TOP LEFT: Meerkat behind a mountain of fluffy freshly folded white towels, on a rooftop at sunset, serious expression.
- scene-701　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings staring at a huge pink piggy bank at eye level, in a locker room, startled expression.
- scene-444　BOTTOM LEFT: Corgi peeking from behind a huge colorful pile of presents, in a brightly lit supermarket, staring into camera.
- scene-585　BOTTOM RIGHT: Astronaut in a plain white unmarked space suit with reflective visor studying a large white jigsaw puzzle missing just one piece, in a greenhouse, eyes wide open.

### 47 組目

- scene-220　TOP LEFT: Giant panda emerging from behind a newspaper made of completely blank paper, in a locker room, startled expression.
- scene-599　TOP RIGHT: Man in a straw hat facing a very large round aquarium with one tiny goldfish, in an abandoned retro diner, wistful sideways glance.
- scene-404　BOTTOM LEFT: Golden retriever studying a fragile tower of wooden blocks, on a wooden stage under a spotlight, utter confusion.
- scene-515　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape behind a neat line of tiny yellow toy ducks, on a rooftop at sunset, serious expression.

### 48 組目

- scene-248　TOP LEFT: Hedgehog looking up at a tower of bamboo steamers, in an abandoned retro diner, wistful sideways glance.
- scene-500　TOP RIGHT: Woman in an apron gazing closely at a small snail perched on a leaf, in a serene bamboo garden, eyes wide open.
- scene-629　BOTTOM LEFT: Owl facing a neat row of miniature traffic cones, in a brightly lit supermarket, staring into camera.
- scene-728　BOTTOM RIGHT: Man in work clothes peering around a large antique globe, secretive, at the foot of Mount Fuji, a look of complete pride.

### 49 組目

- scene-279　TOP LEFT: Polar bear looking up at a tower of teacups far taller than the subject, on a wooden stage under a spotlight, utter confusion.
- scene-502　TOP RIGHT: Woman in a hat next to a grand bouquet of broccoli in wrapping paper, in an abandoned retro diner, wistful sideways glance.
- scene-346　BOTTOM LEFT: White cat in a laundromat gazing inside a big glass washer with only one red sock, black and white documentary photography, eager anticipation.
- scene-736　BOTTOM RIGHT: Man in a tuxedo visiting a gallery studying a framed painting of a fried egg, black and white documentary photography, startled expression.

### 50 組目

- scene-352　TOP LEFT: Red panda looking straight into the mouth of a massive tuba, on a white sandy beach, eyes shut in bliss.
- scene-170　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor looking down into a miniature dollhouse, in a train compartment, serious expression.
- scene-384　BOTTOM LEFT: Capybara staring at a giant red heart-shaped chocolate in an open box, at the foot of Mount Fuji, a look of complete pride.
- scene-519　BOTTOM RIGHT: Man in a suit leaning close to a small silver service bell, waiting, in a train compartment, serious expression.

### 51 組目

- scene-487　TOP LEFT: Goat behind a line of tiny green bonsai trees, on a rooftop at sunset, serious expression.
- scene-117　TOP RIGHT: Stage magician with a tall black top hat and a cape in front of the screen of a vintage box television showing only static, in a glamorous hotel lobby, sleepy expression.
- scene-672　BOTTOM LEFT: White rabbit staring at a tiny yellow toy submarine in a big glass bowl of water, on a white sandy beach, eyes shut in bliss.
- scene-549　BOTTOM RIGHT: Woman in a suit eagerly peering around a row of bowling pins, in a brightly lit supermarket, staring into camera.

### 52 組目

- scene-595　TOP LEFT: Owl waiting at the goal of a toy car race on the floor, in a softly lit library, staring into camera.
- scene-395　TOP RIGHT: Adult bride in a modest white wedding gown and veil gazing at a giant yellow rubber boot full of flowers, on a white sandy beach, eyes shut in bliss.
- scene-660　BOTTOM LEFT: Hamster spying on a pink flamingo lawn ornament, in a greenhouse, eyes wide open.
- scene-110　BOTTOM RIGHT: Man in work clothes at a press conference confronted with dozens of microphones, in a colorful party hall, head tilted curiously.

### 53 組目

- scene-709　TOP LEFT: Shiba Inu standing next to a shiny disco ball, flecks of reflected light, in a softly lit library, staring into camera.
- scene-227　TOP RIGHT: Man in blue gazing at a raw white egg in an elaborate gold crown, in a colorful party hall, head tilted curiously.
- scene-539　BOTTOM LEFT: Squirrel sitting in the middle of a circle of alarm clocks with blank faces, in the middle of a baseball stadium, sleepy expression.
- scene-486　BOTTOM RIGHT: Man in a straw hat with a single soap bubble hanging right in front of the nose, in an abandoned retro diner, wistful sideways glance.

### 54 組目

- scene-546　TOP LEFT: Capybara facing an ornate open treasure chest full of potatoes, in the middle of a baseball stadium, sleepy expression.
- scene-613　TOP RIGHT: Man in a suit gazing at a bright gold trophy filled with popcorn, in a brightly lit supermarket, staring into camera.
- scene-264　BOTTOM LEFT: Alpaca staring at a bright red boxing glove on a silk cushion, in a cozy retro kitchen, wistful sideways glance.
- scene-153　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume in a warmly lit cinema facing a giant popcorn bucket, black and white documentary photography, head tilted curiously.

### 55 組目

- scene-301　TOP LEFT: White rabbit at the net of a ping pong table with a pyramid of balls, in a serene bamboo garden, eyes wide open.
- scene-664　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings meeting a tiny yellow duckling beak to nose, in a sunny tatami room, startled expression.
- scene-146　BOTTOM LEFT: Corgi amid a crowd of teddy bears of different sizes, inside a luxury airplane cabin, eager anticipation.
- scene-353　BOTTOM RIGHT: Bearded man looking at a single carrot on a lavish silver serving tray, on a quiet railway platform, unimpressed gaze.

### 56 組目

- scene-136　TOP LEFT: Meerkat peeking out between two enormous sunflowers, in a sunny tatami room, startled expression.
- scene-697　TOP RIGHT: Gray-haired woman surrounded by dozens of round bright orange pumpkins, in a recording studio, unimpressed gaze.
- scene-509　BOTTOM LEFT: Goat under a very small striped parasol, wide angle, in a rustic seaside fishing village, eyes shut in bliss.
- scene-209　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil next to a heap of red apples with a lone green apple on top, on a quiet railway platform, unimpressed gaze.

### 57 組目

- scene-338　TOP LEFT: Penguin standing proudly next to a sandcastle with a tiny plain red flag, black and white documentary photography, sleepy expression.
- scene-449　TOP RIGHT: Woman in a yellow raincoat behind a huge pile of bright yellow lemons, on a wooden stage under a spotlight, utter confusion.
- scene-714　BOTTOM LEFT: Fox surrounded by dozens of fluffy yellow chicks, at the foot of Mount Fuji, a look of complete pride.
- scene-215　BOTTOM RIGHT: Woman with glasses next to an open suitcase stuffed with tennis balls, in front of a crowd of applauding fully clothed adults, a look of complete pride.

### 58 組目

- 見送り　TOP LEFT: Duck at a white wedding table next to a lone plate of sushi, black and white documentary photography, eyes shut in bliss.
- scene-304　TOP RIGHT: Woman in a suit studying a tiny cactus on a chessboard, in a rustic seaside fishing village, eyes shut in bliss.
- scene-258　BOTTOM LEFT: Otter at a Japanese tea table facing a giant triangular rice ball, in a modern art studio, utter confusion.
- scene-455　BOTTOM RIGHT: Man in a straw hat with a small blue butterfly resting on the nose, in front of a crowd of applauding fully clothed adults, a look of complete pride.

### 59 組目

- scene-149　TOP LEFT: Giant panda peering over an enormous mountain of spaghetti, in a boardroom with night city view, eager anticipation.
- scene-315　TOP RIGHT: Man in work clothes looking across a field of tiny blue and white origami cranes, inside a luxury airplane cabin, eager anticipation.
- scene-171　BOTTOM LEFT: Shiba Inu gazing up at a red paper airplane suspended midair, in a cozy retro kitchen, wistful sideways glance.
- scene-586　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume listening to a very old gramophone with a huge brass horn, in a glamorous hotel lobby, sleepy expression.

### 60 組目

- scene-216　TOP LEFT: Raccoon next to a little red wagon carrying a huge cabbage, in a train compartment, serious expression.
- scene-607　TOP RIGHT: Woman in an apron seated on a throne of rich red velvet, looking to one side, in a modern art studio, utter confusion.
- scene-280　BOTTOM LEFT: White cat face peeking through a gigantic glazed donut hole, in a colorful party hall, head tilted curiously.
- scene-593　BOTTOM RIGHT: Man in blue behind a neat row of bright rainbow colored pencils, in front of a crowd of applauding fully clothed adults, a look of complete pride.

### 61 組目

- scene-472　TOP LEFT: Hamster looking intently at a little red toy train circling on tracks, in a softly lit library, staring into camera.
- scene-647　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings at a shiny grand piano keyboard as if about to play, in the middle of a baseball stadium, sleepy expression.
- 見送り　BOTTOM LEFT: Red panda next to a huge pair of scissors and a single green chive, in a greenhouse, eyes wide open.
- scene-402　BOTTOM RIGHT: Bearded man at a large polished drum set, caught mid-rehearsal, inside a luxury airplane cabin, eager anticipation.

### 62 組目

- scene-355　TOP LEFT: Fox gazing into a vintage camera on a tripod, in a recording studio, unimpressed gaze.
- scene-653　TOP RIGHT: Man in a suit facing a very small desktop fan, windblown, in a recording studio, unimpressed gaze.
- scene-460　BOTTOM LEFT: Giant panda confronted with a big white cake with just one unlit candle, in a modern art studio, utter confusion.
- scene-506　BOTTOM RIGHT: Woman in red leaning close to a tiny house of cards trembling on the table, in a sunny tatami room, startled expression.

### 63 組目

- scene-154　TOP LEFT: Tortoise staring at a large round mirror ball on a green putting green, black and white documentary photography, head tilted curiously.
- scene-707　TOP RIGHT: Man with glasses leaning out from between red velvet stage curtains, on a white sandy beach, eyes shut in bliss.
- scene-579　BOTTOM LEFT: Ginger cat looking closely at a very tall soft serve ice cream, on a sunny veranda with lush greenery, head tilted curiously.
- scene-184　BOTTOM RIGHT: Gray-haired man under a shower of large colorful confetti looking up surprised, in a serene bamboo garden, eyes wide open.

### 64 組目

- scene-413　TOP LEFT: Meerkat watching a bright yellow banana on a pristine white pillow, in a greenhouse, eyes wide open.
- scene-132　TOP RIGHT: Man in a tuxedo looking up through a big pink inflatable swim ring, on a sunny veranda with lush greenery, head tilted curiously.
- scene-420　BOTTOM LEFT: White cat peering past a sandwich with far too many layers, in a cozy retro kitchen, wistful sideways glance.
- scene-200　BOTTOM RIGHT: Gray-haired woman face very close to an ancient rotary dial telephone, in a boardroom with night city view, eager anticipation.

### 65 組目

- scene-203　TOP LEFT: Sheep in front of the screen of a vintage box television showing only static, at the foot of Mount Fuji, eyes shut in bliss.
- scene-172　TOP RIGHT: Woman in a lab coat staring at a huge pink piggy bank at eye level, in a brightly lit supermarket, wistful sideways glance.
- scene-205　BOTTOM LEFT: Alpaca peeking from behind a huge colorful pile of presents, in a boardroom with night city view, serious expression.
- scene-243　BOTTOM RIGHT: Woman in an apron next to a grand bouquet of broccoli in wrapping paper, on a rooftop at sunset, eager anticipation.

### 66 組目

- scene-452　TOP LEFT: Red panda facing an ornate open treasure chest full of potatoes, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.
- scene-300　TOP RIGHT: Man in a suit behind a line of tiny green bonsai trees, in a colorful party hall, unimpressed gaze.
- scene-677　BOTTOM LEFT: Tortoise in a laundromat gazing inside a big glass washer with only one red sock, at night under spotlights, head tilted curiously.
- scene-115　BOTTOM RIGHT: Man with glasses gazing into a vintage camera on a tripod, in a glamorous hotel lobby, eyes wide open.

### 67 組目

- scene-584　TOP LEFT: Penguin standing next to a shiny disco ball, flecks of reflected light, inside a luxury airplane cabin, serious expression.
- scene-716　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor standing proudly next to a sandcastle with a tiny plain red flag, at night under spotlights, eyes shut in bliss.
- scene-637　BOTTOM LEFT: Hamster gazing at a raw white egg in an elaborate gold crown, in a serene bamboo garden, sleepy expression.
- scene-458　BOTTOM RIGHT: Woman in a suit spying on a pink flamingo lawn ornament, in a rustic seaside fishing village, a look of complete pride.

### 68 組目

- scene-382　TOP LEFT: Otter behind a neat row of bright rainbow colored pencils, on a wooden stage under a spotlight, startled expression.
- scene-118　TOP RIGHT: Woman with glasses examining a plump ripe watermelon wearing dark sunglasses, in the middle of a baseball stadium, eyes wide open.
- scene-219　BOTTOM LEFT: Owl sitting in the middle of a circle of alarm clocks with blank faces, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.
- scene-313　BOTTOM RIGHT: Woman in a lab coat peering over an enormous mountain of spaghetti, on a quiet railway platform, head tilted curiously.

### 69 組目

- scene-553　TOP LEFT: Giant panda next to an open suitcase stuffed with tennis balls, on a wooden stage under a spotlight, startled expression.
- scene-125　TOP RIGHT: Gray-haired woman looking up at a tower of bamboo steamers, on a rooftop at sunset, eager anticipation.
- scene-571　BOTTOM LEFT: Hedgehog at a white wedding table next to a lone plate of sushi, at night under spotlights, utter confusion.
- scene-211　BOTTOM RIGHT: Man in a tuxedo amid a crowd of teddy bears of different sizes, in a recording studio, head tilted curiously.

### 70 組目

- scene-483　TOP LEFT: Squirrel gazing at a giant yellow rubber boot full of flowers, in a locker room, utter confusion.
- scene-297　TOP RIGHT: Man in blue behind a neat line of tiny yellow toy ducks, in a colorful party hall, unimpressed gaze.
- scene-182　BOTTOM LEFT: Duck at a shiny grand piano keyboard as if about to play, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.
- scene-615　BOTTOM RIGHT: Man in a straw hat under a shower of large colorful confetti looking up surprised, on a white sandy beach, a look of complete pride.

### 71 組目

- scene-439　TOP LEFT: Goat staring at a large round mirror ball on a green putting green, at night under spotlights, sleepy expression.
- scene-80　TOP RIGHT: Woman in a kimono emerging from behind a newspaper made of completely blank paper, in a brightly lit supermarket, wistful sideways glance.
- scene-299　BOTTOM LEFT: Hamster meeting a tiny yellow duckling beak to nose, in a softly lit library, wistful sideways glance.
- scene-453　BOTTOM RIGHT: Edo samurai with topknot in traditional robes, no weapons facing a neat row of miniature traffic cones, in a boardroom with night city view, serious expression.

### 72 組目

- scene-451　TOP LEFT: Alpaca looking closely at a very tall soft serve ice cream, in a greenhouse, sleepy expression.
- scene-434　TOP RIGHT: Gray-haired man leaning out from between red velvet stage curtains, in a locker room, utter confusion.
- scene-335　BOTTOM LEFT: Capybara peering past a sandwich with far too many layers, in a train compartment, eager anticipation.
- scene-543　BOTTOM RIGHT: Bearded man visiting a gallery studying a framed painting of a fried egg, at night under spotlights, wistful sideways glance.

### 73 組目

- scene-544　TOP LEFT: Red panda gazing at a bright gold trophy filled with popcorn, in a boardroom with night city view, serious expression.
- scene-373　TOP RIGHT: Woman in a suit peeking out between two enormous sunflowers, in a softly lit library, wistful sideways glance.
- scene-671　BOTTOM LEFT: Corgi facing a very large round aquarium with one tiny goldfish, on a rooftop at sunset, eager anticipation.
- scene-535　BOTTOM RIGHT: Woman in an apron surrounded by dozens of round bright orange pumpkins, in a glamorous hotel lobby, eyes wide open.

### 74 組目

- scene-592　TOP LEFT: Sheep behind a huge pile of bright yellow lemons, in a cozy retro kitchen, staring into camera.
- scene-363　TOP RIGHT: Woman in a hat face peeking through a gigantic glazed donut hole, in a serene bamboo garden, sleepy expression.
- scene-433　BOTTOM LEFT: Fox studying a tiny cactus on a chessboard, in a sunny tatami room, utter confusion.
- scene-235　BOTTOM RIGHT: Man in a tuxedo leaning close to a tiny house of cards trembling on the table, in a softly lit library, wistful sideways glance.

### 75 組目

- scene-492　TOP LEFT: Shiba Inu watching a bright yellow banana on a pristine white pillow, in a rustic seaside fishing village, a look of complete pride.
- scene-186　TOP RIGHT: Adult ballerina in full long sleeved ballet costume with a single soap bubble hanging right in front of the nose, on a rooftop at sunset, eager anticipation.
- scene-459　BOTTOM LEFT: Polar bear at the net of a ping pong table with a pyramid of balls, on a white sandy beach, a look of complete pride.
- scene-331　BOTTOM RIGHT: Gray-haired woman studying a large white jigsaw puzzle missing just one piece, in a rustic seaside fishing village, a look of complete pride.

### 76 組目

- scene-574　TOP LEFT: Tortoise staring at a giant red heart-shaped chocolate in an open box, in a modern art studio, startled expression.
- scene-204　TOP RIGHT: Chef in a white hat behind a mountain of fluffy freshly folded white towels, in a colorful party hall, unimpressed gaze.
- scene-651　BOTTOM LEFT: Owl studying a fragile tower of wooden blocks, in a cozy retro kitchen, staring into camera.
- scene-493　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape eagerly peering around a row of bowling pins, in a boardroom with night city view, serious expression.

### 77 組目

- scene-517　TOP LEFT: Capybara next to a little red wagon carrying a huge cabbage, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-183　TOP RIGHT: Woman in a suit confronted with a big white cake with just one unlit candle, in an abandoned retro diner, staring into camera.
- scene-316　BOTTOM LEFT: Corgi facing a very small desktop fan, windblown, in a glamorous hotel lobby, eyes wide open.
- scene-661　BOTTOM RIGHT: Astronaut in a plain white unmarked space suit with reflective visor looking straight into the mouth of a massive tuba, in a locker room, utter confusion.

### 78 組目

- scene-109　TOP LEFT: Otter face very close to an ancient rotary dial telephone, on a quiet railway platform, head tilted curiously.
- scene-181　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons waiting at the goal of a toy car race on the floor, inside a luxury airplane cabin, serious expression.
- scene-700　BOTTOM LEFT: Ginger cat next to a heap of red apples with a lone green apple on top, in the middle of a baseball stadium, eyes wide open.
- scene-478　BOTTOM RIGHT: Woman in a kimono at a press conference confronted with dozens of microphones, in a serene bamboo garden, sleepy expression.

### 79 組目

- scene-597　TOP LEFT: Raccoon at a Japanese tea table facing a giant triangular rice ball, in an abandoned retro diner, staring into camera.
- scene-277　TOP RIGHT: Woman with glasses gazing at a very tall stack of pancakes with dripping butter, in a recording studio, head tilted curiously.
- scene-406　BOTTOM LEFT: Duck leaning close to a small silver service bell, waiting, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-281　BOTTOM RIGHT: Woman in a yellow raincoat looking up through a big pink inflatable swim ring, in a greenhouse, sleepy expression.

### 80 組目

- scene-321　TOP LEFT: Golden retriever under a very small striped parasol, wide angle, in a sunny tatami room, utter confusion.
- scene-540　TOP RIGHT: Chef in a white hat looking intently at a little red toy train circling on tracks, inside a luxury airplane cabin, serious expression.
- scene-357　BOTTOM LEFT: Alpaca with a small blue butterfly resting on the nose, on a wooden stage under a spotlight, startled expression.
- 見送り　BOTTOM RIGHT: Man with glasses next to a huge pair of scissors and a single green chive, in a rustic seaside fishing village, a look of complete pride.

### 81 組目

- scene-557　TOP LEFT: Squirrel seated on a throne of rich red velvet, looking to one side, in an abandoned retro diner, staring into camera.
- scene-679　TOP RIGHT: Gray-haired woman looking at a single carrot on a lavish silver serving tray, in the middle of a baseball stadium, eyes wide open.
- scene-695　BOTTOM LEFT: Owl staring at a bright red boxing glove on a silk cushion, in a train compartment, eager anticipation.
- scene-443　BOTTOM RIGHT: Woman in an apron looking up at a bouquet of many floating red balloons, in a softly lit library, wistful sideways glance.

### 82 組目

- scene-133　TOP LEFT: Goat peering around a large antique globe, secretive, in a modern art studio, startled expression.
- scene-499　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor looking across a field of tiny blue and white origami cranes, in a recording studio, head tilted curiously.
- scene-569　BOTTOM LEFT: Polar bear gazing up at a red paper airplane suspended midair, in a train compartment, eager anticipation.
- scene-684　BOTTOM RIGHT: Man in a suit listening to a very old gramophone with a huge brass horn, at the foot of Mount Fuji, eyes shut in bliss.

### 83 組目

- scene-188　TOP LEFT: Corgi nose nearly touching a small windup tin robot, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-244　TOP RIGHT: Woman in red in a warmly lit cinema facing a giant popcorn bucket, at night under spotlights, sleepy expression.
- scene-566　BOTTOM LEFT: Sheep at a large polished drum set, caught mid-rehearsal, in a recording studio, head tilted curiously.
- scene-320　BOTTOM RIGHT: Woman in a yellow raincoat looking down into a miniature dollhouse, on a sunny veranda with lush greenery, unimpressed gaze.

### 84 組目

- scene-554　TOP LEFT: Alpaca staring at a tiny yellow toy submarine in a big glass bowl of water, in a locker room, utter confusion.
- scene-473　TOP RIGHT: Woman with glasses surrounded by dozens of fluffy yellow chicks, in a modern art studio, startled expression.
- scene-562　BOTTOM LEFT: Golden retriever gazing closely at a small snail perched on a leaf, on a white sandy beach, a look of complete pride.
- scene-713　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil looking up at a tower of teacups far taller than the subject, in a cozy retro kitchen, staring into camera.

### 85 組目

- scene-556　TOP LEFT: White rabbit in a warmly lit cinema facing a giant popcorn bucket, shot from floor level, eyes shut in bliss.
- scene-655　TOP RIGHT: Woman in a suit waiting at the goal of a toy car race on the floor, in a recording studio, unimpressed gaze.
- scene-191　BOTTOM LEFT: Fox facing a neat row of miniature traffic cones, on a quiet railway platform, unimpressed gaze.
- scene-333　BOTTOM RIGHT: Edo samurai with topknot in traditional robes, no weapons gazing at a bright gold trophy filled with popcorn, on a quiet railway platform, unimpressed gaze.

### 86 組目

- scene-530　TOP LEFT: Hedgehog confronted with a big white cake with just one unlit candle, on a rooftop at sunset, serious expression.
- scene-432　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor in a laundromat gazing inside a big glass washer with only one red sock, shot from floor level, sleepy expression.
- scene-411　BOTTOM LEFT: Hamster behind a line of tiny green bonsai trees, in a serene bamboo garden, eyes wide open.
- scene-601　BOTTOM RIGHT: Woman in a hat looking up at a tower of bamboo steamers, in a colorful party hall, head tilted curiously.

### 87 組目

- scene-101　TOP LEFT: Owl next to an open suitcase stuffed with tennis balls, in a cozy retro kitchen, wistful sideways glance.
- scene-573　TOP RIGHT: Woman in a lab coat in front of the screen of a vintage box television showing only static, in a modern art studio, utter confusion.
- scene-290　BOTTOM LEFT: Corgi behind a huge pile of bright yellow lemons, in a train compartment, serious expression.
- scene-364　BOTTOM RIGHT: Woman in an apron behind a mountain of fluffy freshly folded white towels, in a serene bamboo garden, eyes wide open.

### 88 組目

- scene-306　TOP LEFT: Polar bear listening to a very old gramophone with a huge brass horn, in a modern art studio, utter confusion.
- scene-155　TOP RIGHT: Man in a suit facing an ornate open treasure chest full of potatoes, on a wooden stage under a spotlight, utter confusion.
- scene-507　BOTTOM LEFT: Red panda looking at a single carrot on a lavish silver serving tray, in front of a crowd of applauding fully clothed adults, a look of complete pride.
- scene-162　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape at a large polished drum set, caught mid-rehearsal, in a glamorous hotel lobby, sleepy expression.

### 89 組目

- scene-565　TOP LEFT: Fox meeting a tiny yellow duckling beak to nose, inside a luxury airplane cabin, eager anticipation.
- scene-271　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings leaning out from between red velvet stage curtains, in a brightly lit supermarket, staring into camera.
- scene-387　BOTTOM LEFT: Golden retriever studying a large white jigsaw puzzle missing just one piece, in a sunny tatami room, startled expression.
- scene-273　BOTTOM RIGHT: Woman in red staring at a huge pink piggy bank at eye level, in a boardroom with night city view, eager anticipation.

### 90 組目

- scene-131　TOP LEFT: Tortoise peering past a sandwich with far too many layers, on a sunny veranda with lush greenery, head tilted curiously.
- scene-358　TOP RIGHT: Man in a straw hat behind a neat line of tiny yellow toy ducks, in a serene bamboo garden, eyes wide open.
- scene-729　BOTTOM LEFT: Capybara looking straight into the mouth of a massive tuba, in a brightly lit supermarket, staring into camera.
- scene-516　BOTTOM RIGHT: Man in blue studying a tiny cactus on a chessboard, in a softly lit library, staring into camera.

### 91 組目

- scene-310　TOP LEFT: Duck staring at a giant red heart-shaped chocolate in an open box, in an abandoned retro diner, wistful sideways glance.
- scene-622　TOP RIGHT: Woman in a lab coat gazing closely at a small snail perched on a leaf, in a locker room, startled expression.
- scene-165　BOTTOM LEFT: Otter leaning close to a small silver service bell, waiting, in a greenhouse, eyes wide open.
- scene-467　BOTTOM RIGHT: Astronaut in a plain white unmarked space suit with reflective visor visiting a gallery studying a framed painting of a fried egg, shot from floor level, eager anticipation.

### 92 組目

- scene-710　TOP LEFT: Alpaca next to a little red wagon carrying a huge cabbage, in a greenhouse, eyes wide open.
- scene-401　TOP RIGHT: Adult ballerina in full long sleeved ballet costume gazing at a raw white egg in an elaborate gold crown, on a white sandy beach, eyes shut in bliss.
- scene-327　BOTTOM LEFT: Owl eagerly peering around a row of bowling pins, on a quiet railway platform, unimpressed gaze.
- scene-588　BOTTOM RIGHT: Woman in a suit gazing at a very tall stack of pancakes with dripping butter, in a glamorous hotel lobby, sleepy expression.

### 93 組目

- scene-409　TOP LEFT: Penguin peering around a large antique globe, secretive, in an abandoned retro diner, wistful sideways glance.
- 見送り　TOP RIGHT: Man in a suit at a white wedding table next to a lone plate of sushi, shot from floor level, staring into camera.
- scene-272　BOTTOM LEFT: Tortoise studying a fragile tower of wooden blocks, in a train compartment, serious expression.
- scene-504　BOTTOM RIGHT: Gray-haired man standing next to a shiny disco ball, flecks of reflected light, in a recording studio, unimpressed gaze.

### 94 組目

- scene-390　TOP LEFT: Hamster at a press conference confronted with dozens of microphones, on a white sandy beach, eyes shut in bliss.
- scene-551　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons surrounded by dozens of fluffy yellow chicks, in an abandoned retro diner, wistful sideways glance.
- scene-397　BOTTOM LEFT: Corgi staring at a tiny yellow toy submarine in a big glass bowl of water, in a brightly lit supermarket, staring into camera.
- scene-429　BOTTOM RIGHT: Bearded man behind a neat row of bright rainbow colored pencils, in a cozy retro kitchen, wistful sideways glance.

### 95 組目

- scene-659　TOP LEFT: Otter at the net of a ping pong table with a pyramid of balls, in a locker room, startled expression.
- scene-212　TOP RIGHT: Man with glasses peeking out between two enormous sunflowers, inside a luxury airplane cabin, eager anticipation.
- 見送り　BOTTOM LEFT: Duck next to a huge pair of scissors and a single green chive, in a sunny tatami room, startled expression.
- scene-689　BOTTOM RIGHT: Chef in a white hat looking down into a miniature dollhouse, in a greenhouse, eyes wide open.

### 96 組目

- scene-426　TOP LEFT: Alpaca leaning close to a tiny house of cards trembling on the table, inside a luxury airplane cabin, eager anticipation.
- scene-538　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings with a small blue butterfly resting on the nose, in a cozy retro kitchen, wistful sideways glance.
- scene-669　BOTTOM LEFT: Owl looking up through a big pink inflatable swim ring, in a rustic seaside fishing village, eyes shut in bliss.
- scene-77　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil looking up at a bouquet of many floating red balloons, inside a luxury airplane cabin, eager anticipation.

### 97 組目

- scene-526　TOP LEFT: Ginger cat face peeking through a gigantic glazed donut hole, on a white sandy beach, eyes shut in bliss.
- scene-345　TOP RIGHT: Man in blue staring at a bright red boxing glove on a silk cushion, on a sunny veranda with lush greenery, head tilted curiously.
- scene-187　BOTTOM LEFT: Golden retriever gazing at a giant yellow rubber boot full of flowers, in a brightly lit supermarket, staring into camera.
- scene-217　BOTTOM RIGHT: Woman in a lab coat spying on a pink flamingo lawn ornament, in a sunny tatami room, startled expression.

### 98 組目

- scene-448　TOP LEFT: Shiba Inu face very close to an ancient rotary dial telephone, in the middle of a baseball stadium, sleepy expression.
- scene-348　TOP RIGHT: Man in a tuxedo examining a plump ripe watermelon wearing dark sunglasses, in front of a crowd of applauding fully clothed adults, a look of complete pride.
- scene-288　BOTTOM LEFT: Capybara surrounded by dozens of round bright orange pumpkins, at the foot of Mount Fuji, a look of complete pride.
- scene-721　BOTTOM RIGHT: Man in a suit watching a bright yellow banana on a pristine white pillow, in a sunny tatami room, startled expression.

### 99 組目

- scene-139　TOP LEFT: Duck peeking from behind a huge colorful pile of presents, on a quiet railway platform, unimpressed gaze.
- scene-334　TOP RIGHT: Woman in a suit at a shiny grand piano keyboard as if about to play, on a wooden stage under a spotlight, utter confusion.
- scene-167　BOTTOM LEFT: White rabbit looking closely at a very tall soft serve ice cream, in a rustic seaside fishing village, eyes shut in bliss.
- scene-236　BOTTOM RIGHT: Man with glasses looking across a field of tiny blue and white origami cranes, in a glamorous hotel lobby, sleepy expression.

### 100 組目

- scene-163　TOP LEFT: White cat seated on a throne of rich red velvet, looking to one side, on a rooftop at sunset, serious expression.
- scene-317　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor facing a very large round aquarium with one tiny goldfish, in a colorful party hall, head tilted curiously.
- scene-436　BOTTOM LEFT: Red panda facing a very small desktop fan, windblown, at the foot of Mount Fuji, a look of complete pride.
- scene-121　BOTTOM RIGHT: Gray-haired man sitting in the middle of a circle of alarm clocks with blank faces, on a wooden stage under a spotlight, utter confusion.

### 101 組目

- scene-95　TOP LEFT: Raccoon staring at a large round mirror ball on a green putting green, shot from floor level, eyes shut in bliss.
- scene-392　TOP RIGHT: Woman in a yellow raincoat amid a crowd of teddy bears of different sizes, in a glamorous hotel lobby, sleepy expression.
- scene-330　BOTTOM LEFT: Hedgehog nose nearly touching a small windup tin robot, in a greenhouse, eyes wide open.
- scene-650　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil gazing up at a red paper airplane suspended midair, on a sunny veranda with lush greenery, head tilted curiously.

### 102 組目

- scene-686　TOP LEFT: Goat under a shower of large colorful confetti looking up surprised, in a locker room, startled expression.
- scene-130　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings looking intently at a little red toy train circling on tracks, in a recording studio, unimpressed gaze.
- scene-642　BOTTOM LEFT: Shiba Inu gazing into a vintage camera on a tripod, at the foot of Mount Fuji, a look of complete pride.
- scene-350　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume looking up at a tower of teacups far taller than the subject, in a train compartment, serious expression.

### 103 組目

- scene-114　TOP LEFT: White rabbit next to a grand bouquet of broccoli in wrapping paper, in a colorful party hall, head tilted curiously.
- scene-545　TOP RIGHT: Man in blue peering over an enormous mountain of spaghetti, in the middle of a baseball stadium, sleepy expression.
- scene-229　BOTTOM LEFT: Tortoise standing proudly next to a sandcastle with a tiny plain red flag, shot from floor level, utter confusion.
- scene-284　BOTTOM RIGHT: Edo samurai with topknot in traditional robes, no weapons next to a heap of red apples with a lone green apple on top, in front of a crowd of applauding fully clothed adults, a look of complete pride.

### 104 組目

- scene-656　TOP LEFT: Sheep emerging from behind a newspaper made of completely blank paper, in a boardroom with night city view, eager anticipation.
- scene-578　TOP RIGHT: Woman in a hat under a very small striped parasol, wide angle, in a softly lit library, staring into camera.
- scene-127　BOTTOM LEFT: Golden retriever with a single soap bubble hanging right in front of the nose, in a colorful party hall, head tilted curiously.
- scene-189　BOTTOM RIGHT: Woman in a yellow raincoat at a Japanese tea table facing a giant triangular rice ball, on a rooftop at sunset, serious expression.

### 105 組目

- scene-107　TOP LEFT: Squirrel visiting a gallery studying a framed painting of a fried egg, with a crowd of adults in the background, head tilted curiously.
- scene-602　TOP RIGHT: Woman in a kimono peeking out between two enormous sunflowers, in a recording studio, head tilted curiously.
- scene-537　BOTTOM LEFT: Corgi looking up at a tower of teacups far taller than the subject, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-596　BOTTOM RIGHT: Woman with glasses watching a bright yellow banana on a pristine white pillow, in a softly lit library, wistful sideways glance.

### 106 組目

- scene-623　TOP LEFT: Hedgehog facing an ornate open treasure chest full of potatoes, in a cozy retro kitchen, staring into camera.
- scene-391　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings facing a very large round aquarium with one tiny goldfish, in a serene bamboo garden, sleepy expression.
- scene-513　BOTTOM LEFT: Raccoon standing proudly next to a sandcastle with a tiny plain red flag, with a crowd of adults in the background, staring into camera.
- 見送り　BOTTOM RIGHT: Woman in red next to a huge pair of scissors and a single green chive, in a softly lit library, wistful sideways glance.

### 107 組目

- scene-239　TOP LEFT: Shiba Inu at a white wedding table next to a lone plate of sushi, with a crowd of adults in the background, serious expression.
- scene-649　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons behind a neat line of tiny yellow toy ducks, on a white sandy beach, a look of complete pride.
- scene-626　BOTTOM LEFT: Otter amid a crowd of teddy bears of different sizes, at the foot of Mount Fuji, eyes shut in bliss.
- scene-630　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil at a large polished drum set, caught mid-rehearsal, at the foot of Mount Fuji, eyes shut in bliss.

### 108 組目

- scene-260　TOP LEFT: Meerkat examining a plump ripe watermelon wearing dark sunglasses, on a wooden stage under a spotlight, startled expression.
- scene-303　TOP RIGHT: Gray-haired man surrounded by dozens of fluffy yellow chicks, on a rooftop at sunset, eager anticipation.
- scene-514　BOTTOM LEFT: Sheep behind a mountain of fluffy freshly folded white towels, on a white sandy beach, a look of complete pride.
- scene-510　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume looking up through a big pink inflatable swim ring, in a sunny tatami room, utter confusion.

### 109 組目

- scene-380　TOP LEFT: Giant panda listening to a very old gramophone with a huge brass horn, in an abandoned retro diner, staring into camera.
- scene-251　TOP RIGHT: Man in a straw hat confronted with a big white cake with just one unlit candle, in a colorful party hall, unimpressed gaze.
- scene-367　BOTTOM LEFT: Hedgehog waiting at the goal of a toy car race on the floor, in a glamorous hotel lobby, eyes wide open.
- scene-100　BOTTOM RIGHT: Woman in a suit staring at a huge pink piggy bank at eye level, on a quiet railway platform, head tilted curiously.

### 110 組目

- scene-685　TOP LEFT: Corgi behind a neat row of bright rainbow colored pencils, in a train compartment, eager anticipation.
- scene-690　TOP RIGHT: Woman in a yellow raincoat face peeking through a gigantic glazed donut hole, in a locker room, utter confusion.
- scene-92　BOTTOM LEFT: Goat in a warmly lit cinema facing a giant popcorn bucket, with a crowd of adults in the background, utter confusion.
- scene-594　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape peering past a sandwich with far too many layers, in a greenhouse, sleepy expression.

### 111 組目

- scene-124　TOP LEFT: Shiba Inu gazing at a very tall stack of pancakes with dripping butter, at the foot of Mount Fuji, eyes shut in bliss.
- scene-633　TOP RIGHT: Adult baseball player with a cap and plain white uniform without markings looking across a field of tiny blue and white origami cranes, at the foot of Mount Fuji, eyes shut in bliss.
- scene-268　BOTTOM LEFT: White rabbit peeking from behind a huge colorful pile of presents, in the middle of a baseball stadium, eyes wide open.
- scene-93　BOTTOM RIGHT: Gray-haired man studying a large white jigsaw puzzle missing just one piece, in a softly lit library, wistful sideways glance.

### 112 組目

- scene-496　TOP LEFT: Sheep at a shiny grand piano keyboard as if about to play, in a cozy retro kitchen, staring into camera.
- scene-199　TOP RIGHT: Woman in red peering over an enormous mountain of spaghetti, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.
- scene-177　BOTTOM LEFT: Meerkat leaning out from between red velvet stage curtains, in a boardroom with night city view, serious expression.
- scene-325　BOTTOM RIGHT: Woman in a kimono standing next to a shiny disco ball, flecks of reflected light, in a glamorous hotel lobby, eyes wide open.

### 113 組目

- scene-606　TOP LEFT: Polar bear in a laundromat gazing inside a big glass washer with only one red sock, with a crowd of adults in the background, eyes shut in bliss.
- scene-658　TOP RIGHT: Woman in a hat behind a huge pile of bright yellow lemons, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-257　BOTTOM LEFT: Fox staring at a giant red heart-shaped chocolate in an open box, on a rooftop at sunset, eager anticipation.
- scene-104　BOTTOM RIGHT: Man in a tuxedo facing a very small desktop fan, windblown, in a modern art studio, startled expression.

### 114 組目

- scene-648　TOP LEFT: Capybara looking closely at a very tall soft serve ice cream, in a sunny tatami room, utter confusion.
- scene-318　TOP RIGHT: Man in a suit with a single soap bubble hanging right in front of the nose, in a serene bamboo garden, sleepy expression.
- scene-612　BOTTOM LEFT: White cat eagerly peering around a row of bowling pins, in the middle of a baseball stadium, eyes wide open.
- scene-476　BOTTOM RIGHT: Man in blue looking up at a tower of bamboo steamers, in a serene bamboo garden, sleepy expression.

### 115 組目

- scene-267　TOP LEFT: Hedgehog spying on a pink flamingo lawn ornament, in a softly lit library, wistful sideways glance.
- scene-488　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons peering around a large antique globe, secretive, on a rooftop at sunset, eager anticipation.
- scene-361　BOTTOM LEFT: Golden retriever leaning close to a tiny house of cards trembling on the table, in a recording studio, head tilted curiously.
- scene-261　BOTTOM RIGHT: Man in work clothes staring at a tiny yellow toy submarine in a big glass bowl of water, in a boardroom with night city view, serious expression.

### 116 組目

- scene-528　TOP LEFT: Alpaca gazing at a raw white egg in an elaborate gold crown, in a locker room, utter confusion.
- scene-627　TOP RIGHT: Man in a straw hat looking intently at a little red toy train circling on tracks, in a glamorous hotel lobby, eyes wide open.
- scene-703　BOTTOM LEFT: White rabbit studying a tiny cactus on a chessboard, inside a luxury airplane cabin, serious expression.
- scene-450　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume looking down into a miniature dollhouse, in a rustic seaside fishing village, a look of complete pride.

### 117 組目

- scene-737　TOP LEFT: Penguin seated on a throne of rich red velvet, looking to one side, in a colorful party hall, unimpressed gaze.
- scene-253　TOP RIGHT: Woman in a yellow raincoat looking up at a bouquet of many floating red balloons, in a recording studio, head tilted curiously.
- scene-372　BOTTOM LEFT: Red panda next to a grand bouquet of broccoli in wrapping paper, in a serene bamboo garden, sleepy expression.
- scene-179　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape surrounded by dozens of round bright orange pumpkins, in a modern art studio, startled expression.

### 118 組目

- scene-698　TOP LEFT: White cat facing a neat row of miniature traffic cones, in the middle of a baseball stadium, eyes wide open.
- scene-412　TOP RIGHT: Man in a tuxedo staring at a bright red boxing glove on a silk cushion, in a greenhouse, sleepy expression.
- scene-501　BOTTOM LEFT: Capybara staring at a large round mirror ball on a green putting green, with a crowd of adults in the background, utter confusion.
- scene-221　BOTTOM RIGHT: Chef in a white hat looking at a single carrot on a lavish silver serving tray, on a wooden stage under a spotlight, startled expression.

### 119 組目

- scene-505　TOP LEFT: Golden retriever gazing up at a red paper airplane suspended midair, in a greenhouse, sleepy expression.
- scene-636　TOP RIGHT: Man in blue behind a line of tiny green bonsai trees, on a white sandy beach, a look of complete pride.
- scene-518　BOTTOM LEFT: Giant panda at a Japanese tea table facing a giant triangular rice ball, in a colorful party hall, unimpressed gaze.
- scene-291　BOTTOM RIGHT: Woman in red with a small blue butterfly resting on the nose, in a train compartment, eager anticipation.

### 120 組目

- scene-521　TOP LEFT: Tortoise at the net of a ping pong table with a pyramid of balls, in a brightly lit supermarket, wistful sideways glance.
- scene-137　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor next to a little red wagon carrying a huge cabbage, in a rustic seaside fishing village, a look of complete pride.
- scene-590　BOTTOM LEFT: Polar bear leaning close to a small silver service bell, waiting, in a rustic seaside fishing village, a look of complete pride.
- scene-735　BOTTOM RIGHT: Gray-haired woman at a press conference confronted with dozens of microphones, in a locker room, utter confusion.

### 121 組目

- scene-631　TOP LEFT: Fox next to a heap of red apples with a lone green apple on top, on a wooden stage under a spotlight, startled expression.
- scene-83　TOP RIGHT: Woman in a hat gazing at a bright gold trophy filled with popcorn, in the middle of a baseball stadium, eyes wide open.
- scene-305　BOTTOM LEFT: Shiba Inu next to an open suitcase stuffed with tennis balls, in a train compartment, eager anticipation.
- scene-224　BOTTOM RIGHT: Edo samurai with topknot in traditional robes, no weapons gazing closely at a small snail perched on a leaf, in a brightly lit supermarket, wistful sideways glance.

### 122 組目

- scene-222　TOP LEFT: Ginger cat gazing into a vintage camera on a tripod, in a modern art studio, startled expression.
- scene-256　TOP RIGHT: Gray-haired man under a very small striped parasol, wide angle, inside a luxury airplane cabin, serious expression.
- scene-608　BOTTOM LEFT: Otter sitting in the middle of a circle of alarm clocks with blank faces, in a cozy retro kitchen, staring into camera.
- scene-497　BOTTOM RIGHT: Adult baseball player with a cap and plain white uniform without markings in front of the screen of a vintage box television showing only static, in an abandoned retro diner, staring into camera.

### 123 組目

- scene-415　TOP LEFT: Squirrel emerging from behind a newspaper made of completely blank paper, on a quiet railway platform, head tilted curiously.
- scene-274　TOP RIGHT: Woman in a lab coat under a shower of large colorful confetti looking up surprised, in a brightly lit supermarket, wistful sideways glance.
- scene-688　BOTTOM LEFT: Golden retriever nose nearly touching a small windup tin robot, in a rustic seaside fishing village, a look of complete pride.
- scene-427　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil looking straight into the mouth of a massive tuba, in a boardroom with night city view, serious expression.

### 124 組目

- scene-491　TOP LEFT: Corgi meeting a tiny yellow duckling beak to nose, in a recording studio, head tilted curiously.
- scene-620　TOP RIGHT: Stage magician with a tall black top hat and a cape gazing at a giant yellow rubber boot full of flowers, in a boardroom with night city view, serious expression.
- scene-336　BOTTOM LEFT: White rabbit studying a fragile tower of wooden blocks, on a sunny veranda with lush greenery, unimpressed gaze.
- 見送り　BOTTOM RIGHT: Man in blue face very close to an ancient rotary dial telephone, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.

### 125 組目

- scene-425　TOP LEFT: Capybara looking at a single carrot on a lavish silver serving tray, in a cozy retro kitchen, wistful sideways glance.
- scene-605　TOP RIGHT: Adult ballerina in full long sleeved ballet costume peeking from behind a huge colorful pile of presents, in front of a crowd of applauding fully clothed adults, a look of complete pride.
- scene-194　BOTTOM LEFT: Meerkat studying a tiny cactus on a chessboard, in a recording studio, unimpressed gaze.
- scene-416　BOTTOM RIGHT: Man in a straw hat looking up at a tower of teacups far taller than the subject, in a greenhouse, eyes wide open.

### 126 組目

- scene-682　TOP LEFT: Giant panda staring at a large round mirror ball on a green putting green, with bokeh fairy lights, staring into camera.
- scene-424　TOP RIGHT: Woman in a yellow raincoat behind a neat line of tiny yellow toy ducks, in a locker room, startled expression.
- scene-240　BOTTOM LEFT: Squirrel at a press conference confronted with dozens of microphones, in a brightly lit supermarket, staring into camera.
- scene-396　BOTTOM RIGHT: Woman in a suit looking intently at a little red toy train circling on tracks, at the foot of Mount Fuji, a look of complete pride.

### 127 組目

- scene-332　TOP LEFT: Raccoon at a large polished drum set, caught mid-rehearsal, in a modern art studio, utter confusion.
- scene-147　TOP RIGHT: Adult bride in a modest white wedding gown and veil behind a mountain of fluffy freshly folded white towels, in a locker room, startled expression.
- scene-639　BOTTOM LEFT: Polar bear leaning close to a tiny house of cards trembling on the table, in a glamorous hotel lobby, sleepy expression.
- scene-282　BOTTOM RIGHT: Man in work clothes gazing into a vintage camera on a tripod, in an abandoned retro diner, wistful sideways glance.

### 128 組目

- scene-308　TOP LEFT: Sheep leaning close to a small silver service bell, waiting, in a sunny tatami room, startled expression.
- scene-563　TOP RIGHT: Man with glasses behind a line of tiny green bonsai trees, in a locker room, startled expression.
- scene-666　BOTTOM LEFT: Alpaca watching a bright yellow banana on a pristine white pillow, inside a luxury airplane cabin, eager anticipation.
- scene-129　BOTTOM RIGHT: Man in a suit at the net of a ping pong table with a pyramid of balls, in a boardroom with night city view, eager anticipation.

### 129 組目

- scene-400　TOP LEFT: Goat standing next to a shiny disco ball, flecks of reflected light, at the foot of Mount Fuji, a look of complete pride.
- scene-354　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons leaning out from between red velvet stage curtains, on a quiet railway platform, unimpressed gaze.
- scene-503　BOTTOM LEFT: Owl behind a neat row of bright rainbow colored pencils, on a sunny veranda with lush greenery, head tilted curiously.
- scene-440　BOTTOM RIGHT: Man in a tuxedo sitting in the middle of a circle of alarm clocks with blank faces, in a train compartment, serious expression.

### 130 組目

- scene-349　TOP LEFT: Duck looking up through a big pink inflatable swim ring, in a softly lit library, staring into camera.
- scene-490　TOP RIGHT: Woman in a suit under a shower of large colorful confetti looking up surprised, in a boardroom with night city view, eager anticipation.
- scene-726　BOTTOM LEFT: White rabbit peering around an elaborate gingerbread house, in a greenhouse, eyes wide open.
- scene-366　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape in a warmly lit cinema facing a giant popcorn bucket, with bokeh fairy lights, staring into camera.

### 131 組目

- scene-91　TOP LEFT: Capybara waiting at the goal of a toy car race on the floor, at the foot of Mount Fuji, a look of complete pride.
- scene-580　TOP RIGHT: Woman in red emerging from behind a newspaper made of completely blank paper, in the middle of a baseball stadium, sleepy expression.
- scene-105　BOTTOM LEFT: Fox surrounded by dozens of round bright orange pumpkins, in an abandoned retro diner, wistful sideways glance.
- scene-97　BOTTOM RIGHT: Adult baseball player with a cap and plain white uniform without markings at a white wedding table next to a lone plate of sushi, with bokeh fairy lights, unimpressed gaze.

### 132 組目

- scene-600　TOP LEFT: Giant panda studying a fragile tower of wooden blocks, in a greenhouse, eyes wide open.
- scene-628　TOP RIGHT: Man in work clothes surrounded by dozens of fluffy yellow chicks, in a colorful party hall, head tilted curiously.
- scene-270　BOTTOM LEFT: Sheep peering past a sandwich with far too many layers, in a rustic seaside fishing village, eyes shut in bliss.
- scene-138　BOTTOM RIGHT: Woman with glasses next to a heap of red apples with a lone green apple on top, in a cozy retro kitchen, wistful sideways glance.

### 133 組目

- scene-225　TOP LEFT: Shiba Inu with a small blue butterfly resting on the nose, on a sunny veranda with lush greenery, head tilted curiously.
- scene-166　TOP RIGHT: Adult bride in a modest white wedding gown and veil in a laundromat gazing inside a big glass washer with only one red sock, with bokeh fairy lights, utter confusion.
- scene-614　BOTTOM LEFT: Duck face very close to an ancient rotary dial telephone, on a wooden stage under a spotlight, utter confusion.
- scene-616　BOTTOM RIGHT: Woman in a hat staring at a huge pink piggy bank at eye level, in the middle of a baseball stadium, sleepy expression.

### 134 組目

- scene-732　TOP LEFT: White rabbit next to a green Christmas tree covered with yellow bananas, in a train compartment, serious expression.
- scene-635　TOP RIGHT: Woman in a suit visiting a gallery studying a framed painting of a fried egg, with bokeh fairy lights, sleepy expression.
- scene-242　BOTTOM LEFT: Ginger cat gazing up at a red paper airplane suspended midair, in a rustic seaside fishing village, eyes shut in bliss.
- scene-218　BOTTOM RIGHT: Man in a suit peering around a large antique globe, secretive, in a colorful party hall, head tilted curiously.

### 135 組目

- scene-731　TOP LEFT: Hedgehog meeting a tiny yellow duckling beak to nose, in a glamorous hotel lobby, sleepy expression.
- scene-465　TOP RIGHT: Woman in an apron face peeking through a gigantic glazed donut hole, in a brightly lit supermarket, staring into camera.
- scene-645　BOTTOM LEFT: Red panda confronted with a big white cake with just one unlit candle, in a serene bamboo garden, eyes wide open.
- scene-667　BOTTOM RIGHT: Man in a straw hat next to an elaborate miniature ferris wheel, in an abandoned retro diner, wistful sideways glance.

### 136 組目

- scene-468　TOP LEFT: Alpaca gazing at a very tall stack of pancakes with dripping butter, in a modern art studio, utter confusion.
- scene-470　TOP RIGHT: Edo samurai with topknot in traditional robes, no weapons amid a crowd of teddy bears of different sizes, in a modern art studio, utter confusion.
- scene-523　BOTTOM LEFT: White cat looking straight into the mouth of a massive tuba, on a quiet railway platform, unimpressed gaze.
- scene-123　BOTTOM RIGHT: Adult bride in a modest white wedding gown and veil at a Japanese tea table facing a giant triangular rice ball, in a serene bamboo garden, eyes wide open.

### 137 組目

- scene-386　TOP LEFT: Sheep seated on a throne of rich red velvet, looking to one side, in a serene bamboo garden, eyes wide open.
- scene-552　TOP RIGHT: Man in a tuxedo gazing at a giant yellow rubber boot full of flowers, on a quiet railway platform, unimpressed gaze.
- scene-210　BOTTOM LEFT: White rabbit facing a very small desktop fan, windblown, in an abandoned retro diner, wistful sideways glance.
- scene-309　BOTTOM RIGHT: Bearded man facing a neat row of miniature traffic cones, in front of a crowd of applauding fully clothed adults, a look of complete pride.

### 138 組目

- scene-464　TOP LEFT: Otter standing proudly next to a sandcastle with a tiny plain red flag, with bokeh fairy lights, serious expression.
- scene-457　TOP RIGHT: Gray-haired man staring at a giant red heart-shaped chocolate in an open box, in a colorful party hall, head tilted curiously.
- scene-485　BOTTOM LEFT: Ginger cat staring at a tiny yellow toy submarine in a big glass bowl of water, on a quiet railway platform, unimpressed gaze.
- scene-564　BOTTOM RIGHT: Astronaut in a plain white unmarked space suit with reflective visor at a shiny grand piano keyboard as if about to play, in a train compartment, serious expression.

### 139 組目

- scene-428　TOP LEFT: Tortoise next to a grand bouquet of broccoli in wrapping paper, on a white sandy beach, eyes shut in bliss.
- scene-730　TOP RIGHT: Woman in an apron gazing at a tiny snowman under a glass dome, in a colorful party hall, head tilted curiously.
- scene-541　BOTTOM LEFT: Owl examining a plump ripe watermelon wearing dark sunglasses, in a cozy retro kitchen, wistful sideways glance.
- scene-520　BOTTOM RIGHT: Man with glasses listening to a very old gramophone with a huge brass horn, on a rooftop at sunset, serious expression.

### 140 組目

- scene-159　TOP LEFT: Hamster gazing closely at a small snail perched on a leaf, in a boardroom with night city view, eager anticipation.
- scene-711　TOP RIGHT: Man in blue looking closely at a very tall soft serve ice cream, in a softly lit library, staring into camera.
- scene-96　BOTTOM LEFT: Sheep under a very small striped parasol, wide angle, in a recording studio, unimpressed gaze.
- scene-668　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume peeking out between two enormous sunflowers, in a glamorous hotel lobby, sleepy expression.

### 141 組目

- scene-419　TOP LEFT: Goat looking across a field of tiny blue and white origami cranes, in a modern art studio, utter confusion.
- scene-228　TOP RIGHT: Man in work clothes facing an ornate open treasure chest full of potatoes, in a train compartment, serious expression.
- scene-489　BOTTOM LEFT: Red panda next to an open suitcase stuffed with tennis balls, on a sunny veranda with lush greenery, head tilted curiously.
- scene-675　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape studying a large white jigsaw puzzle missing just one piece, inside a luxury airplane cabin, eager anticipation.

### 142 組目

- scene-678　TOP LEFT: White cat gazing at a bright gold trophy filled with popcorn, in front of a crowd of applauding fully clothed adults, a look of complete pride.
- scene-437　TOP RIGHT: Chef in a white hat eagerly peering around a row of bowling pins, in front of a crowd of applauding fully clothed adults, a look of complete pride.
- scene-550　BOTTOM LEFT: Polar bear looking up at a tower of bamboo steamers, on a white sandy beach, eyes shut in bliss.
- scene-150　BOTTOM RIGHT: Woman in an apron gazing at a raw white egg in an elaborate gold crown, in a brightly lit supermarket, staring into camera.

### 143 組目

- scene-560　TOP LEFT: Duck nose nearly touching a small windup tin robot, in a sunny tatami room, startled expression.
- scene-385　TOP RIGHT: Woman in a lab coat looking down into a miniature dollhouse, in a sunny tatami room, startled expression.
- scene-292　BOTTOM LEFT: Tortoise in front of the screen of a vintage box television showing only static, on a rooftop at sunset, serious expression.
- scene-103　BOTTOM RIGHT: Woman in red spying on a pink flamingo lawn ornament, inside a luxury airplane cabin, eager anticipation.

### 144 組目

- scene-548　TOP LEFT: Shiba Inu staring at a bright red boxing glove on a silk cushion, in a rustic seaside fishing village, eyes shut in bliss.
- scene-383　TOP RIGHT: Bearded man with a single soap bubble hanging right in front of the nose, on a white sandy beach, eyes shut in bliss.
- scene-466　BOTTOM LEFT: Meerkat facing a very large round aquarium with one tiny goldfish, on a white sandy beach, eyes shut in bliss.
- 見送り　BOTTOM RIGHT: Woman in a kimono next to a huge pair of scissors and a single green chive, inside a luxury airplane cabin, eager anticipation.

### 145 組目

- scene-359　TOP LEFT: Owl behind a huge pile of bright yellow lemons, in a greenhouse, eyes wide open.
- scene-399　TOP RIGHT: Astronaut in a plain white unmarked space suit with reflective visor peering over an enormous mountain of spaghetti, on a wooden stage under a spotlight, utter confusion.
- scene-388　BOTTOM LEFT: Hedgehog next to a little red wagon carrying a huge cabbage, in a sunny tatami room, startled expression.
- scene-369　BOTTOM RIGHT: Man in work clothes looking up at a bouquet of many floating red balloons, in a glamorous hotel lobby, sleepy expression.

### 146 組目

- scene-479　TOP LEFT: Golden retriever gazing at a bright gold trophy filled with popcorn, on a wooden stage under a spotlight, startled expression.
- 見送り　TOP RIGHT: Adult bride in a modest white wedding gown and veil with a single soap bubble hanging right in front of the nose, in a locker room, utter confusion.
- scene-435　BOTTOM LEFT: Giant panda in front of the screen of a vintage box television showing only static, in a colorful party hall, unimpressed gaze.
- scene-339　BOTTOM RIGHT: Man with glasses peeking from behind a huge colorful pile of presents, on a wooden stage under a spotlight, startled expression.

### 147 組目

- scene-604　TOP LEFT: Hamster face peeking through a gigantic glazed donut hole, in a boardroom with night city view, serious expression.
- scene-381　TOP RIGHT: Gray-haired man eagerly peering around a row of bowling pins, on a wooden stage under a spotlight, startled expression.
- scene-73　BOTTOM LEFT: Goat nose nearly touching a small windup tin robot, in a softly lit library, wistful sideways glance.
- scene-644　BOTTOM RIGHT: Woman in red standing proudly next to a sandcastle with a tiny plain red flag, under dramatic light, unimpressed gaze.

### 148 組目

- scene-421　TOP LEFT: Otter at a white wedding table next to a lone plate of sushi, under dramatic light, eyes wide open.
- scene-570　TOP RIGHT: Woman in a kimono looking across a field of tiny blue and white origami cranes, in an abandoned retro diner, staring into camera.
- scene-226　BOTTOM LEFT: Sheep staring at a large round mirror ball on a green putting green, under dramatic light, serious expression.
- scene-687　BOTTOM RIGHT: Woman in a lab coat next to a green Christmas tree covered with yellow bananas, on a sunny veranda with lush greenery, unimpressed gaze.

### 149 組目

- scene-323　TOP LEFT: Capybara gazing up at a red paper airplane suspended midair, in a sunny tatami room, utter confusion.
- scene-176　TOP RIGHT: Man in a tuxedo looking straight into the mouth of a massive tuba, in the middle of a baseball stadium, eyes wide open.
- scene-122　BOTTOM LEFT: Duck gazing at a giant yellow rubber boot full of flowers, in the middle of a baseball stadium, eyes wide open.
- scene-307　BOTTOM RIGHT: Stage magician with a tall black top hat and a cape peeking out between two enormous sunflowers, at the foot of Mount Fuji, eyes shut in bliss.

### 150 組目

- scene-312　TOP LEFT: Ginger cat seated on a throne of rich red velvet, looking to one side, on a white sandy beach, a look of complete pride.
- scene-568　TOP RIGHT: Gray-haired woman next to a grand bouquet of broccoli in wrapping paper, in a locker room, utter confusion.
- scene-289　BOTTOM LEFT: Alpaca next to an elaborate miniature ferris wheel, on a rooftop at sunset, eager anticipation.
- scene-561　BOTTOM RIGHT: Man in a straw hat facing a very small desktop fan, windblown, on a rooftop at sunset, eager anticipation.

### 151 組目

- scene-76　TOP LEFT: Owl surrounded by dozens of fluffy yellow chicks, in a serene bamboo garden, sleepy expression.
- scene-293　TOP RIGHT: Adult bride in a modest white wedding gown and veil gazing closely at a small snail perched on a leaf, on a quiet railway platform, head tilted curiously.
- scene-111　BOTTOM LEFT: Meerkat peering around an elaborate gingerbread house, in a rustic seaside fishing village, a look of complete pride.
- scene-532　BOTTOM RIGHT: Woman in a hat waiting at the goal of a toy car race on the floor, in a modern art studio, startled expression.

### 152 組目

- scene-572　TOP LEFT: Red panda at a press conference confronted with dozens of microphones, in a boardroom with night city view, serious expression.
- scene-164　TOP RIGHT: Woman with glasses under a very small striped parasol, wide angle, in a glamorous hotel lobby, eyes wide open.
- scene-141　BOTTOM LEFT: Capybara behind a line of tiny green bonsai trees, in a brightly lit supermarket, wistful sideways glance.
- scene-708　BOTTOM RIGHT: Chef in a white hat gazing into a vintage camera on a tripod, on a rooftop at sunset, eager anticipation.

### 153 組目

- scene-441　TOP LEFT: Polar bear behind a mountain of fluffy freshly folded white towels, in a brightly lit supermarket, wistful sideways glance.
- scene-484　TOP RIGHT: Woman in a yellow raincoat emerging from behind a newspaper made of completely blank paper, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.
- scene-180　BOTTOM LEFT: Sheep visiting a gallery studying a framed painting of a fried egg, under dramatic light, eyes shut in bliss.
- scene-337　BOTTOM RIGHT: Woman in an apron gazing at a very tall stack of pancakes with dripping butter, in an abandoned retro diner, staring into camera.

### 154 組目

- scene-294　TOP LEFT: Otter gazing at a raw white egg in an elaborate gold crown, in a boardroom with night city view, serious expression.
- scene-445　TOP RIGHT: Woman in red surrounded by dozens of round bright orange pumpkins, on a rooftop at sunset, eager anticipation.
- scene-116　BOTTOM LEFT: Owl leaning out from between red velvet stage curtains, in the middle of a baseball stadium, eyes wide open.
- scene-431　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume next to a heap of red apples with a lone green apple on top, in a train compartment, eager anticipation.

### 155 組目

- scene-720　TOP LEFT: Tortoise next to an open suitcase stuffed with tennis balls, in a greenhouse, sleepy expression.
- scene-611　TOP RIGHT: Adult bride in a modest white wedding gown and veil looking down into a miniature dollhouse, in a softly lit library, wistful sideways glance.
- scene-589　BOTTOM LEFT: Alpaca at the net of a ping pong table with a pyramid of balls, on a quiet railway platform, head tilted curiously.
- scene-527　BOTTOM RIGHT: Gray-haired woman spying on a pink flamingo lawn ornament, in a recording studio, head tilted curiously.

### 156 組目

- scene-156　TOP LEFT: Raccoon staring at a giant red heart-shaped chocolate in an open box, in a serene bamboo garden, sleepy expression.
- scene-575　TOP RIGHT: Man in a tuxedo next to a little red wagon carrying a huge cabbage, in a softly lit library, wistful sideways glance.
- scene-151　BOTTOM LEFT: Polar bear looking at a single carrot on a lavish silver serving tray, in a train compartment, eager anticipation.
- scene-246　BOTTOM RIGHT: Man in a suit facing a very large round aquarium with one tiny goldfish, in a locker room, utter confusion.

### 157 組目

- scene-646　TOP LEFT: White cat standing next to a shiny disco ball, flecks of reflected light, in a modern art studio, startled expression.
- scene-99　TOP RIGHT: Woman with glasses at a shiny grand piano keyboard as if about to play, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-674　BOTTOM LEFT: Meerkat looking up at a tower of bamboo steamers, in a locker room, utter confusion.
- scene-591　BOTTOM RIGHT: Woman in an apron looking up at a tower of teacups far taller than the subject, in a rustic seaside fishing village, a look of complete pride.

### 158 組目

- scene-498　TOP LEFT: Otter in a laundromat gazing inside a big glass washer with only one red sock, under dramatic light, staring into camera.
- scene-223　TOP RIGHT: Woman in a yellow raincoat meeting a tiny yellow duckling beak to nose, at the foot of Mount Fuji, eyes shut in bliss.
- scene-341　BOTTOM LEFT: Goat looking closely at a very tall soft serve ice cream, inside a luxury airplane cabin, serious expression.
- scene-195　BOTTOM RIGHT: Woman in a hat looking intently at a little red toy train circling on tracks, in a modern art studio, startled expression.

### 159 組目

- scene-374　TOP LEFT: Alpaca facing a neat row of miniature traffic cones, on a wooden stage under a spotlight, startled expression.
- scene-202　TOP RIGHT: Gray-haired man looking up through a big pink inflatable swim ring, inside a luxury airplane cabin, serious expression.
- scene-641　BOTTOM LEFT: Golden retriever peering around a large antique globe, secretive, in a serene bamboo garden, sleepy expression.
- scene-683　BOTTOM RIGHT: Man in blue amid a crowd of teddy bears of different sizes, in an abandoned retro diner, staring into camera.

### 160 組目

- scene-456　TOP LEFT: Hedgehog staring at a huge pink piggy bank at eye level, in front of a crowd of applauding fully clothed adults, eyes shut in bliss.
- 見送り　TOP RIGHT: Woman in a suit next to a huge pair of scissors and a single green chive, in a recording studio, head tilted curiously.
- scene-287　BOTTOM LEFT: Sheep facing an ornate open treasure chest full of potatoes, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-576　BOTTOM RIGHT: Woman with glasses behind a neat line of tiny yellow toy ducks, in a brightly lit supermarket, wistful sideways glance.

### 161 組目

- scene-233　TOP LEFT: White cat leaning close to a small silver service bell, waiting, in a softly lit library, wistful sideways glance.
- scene-90　TOP RIGHT: Adult ballerina in full long sleeved ballet costume gazing at a tiny snowman under a glass dome, in a serene bamboo garden, sleepy expression.
- scene-119　BOTTOM LEFT: Capybara confronted with a big white cake with just one unlit candle, on a white sandy beach, a look of complete pride.
- scene-263　BOTTOM RIGHT: Man in a tuxedo studying a large white jigsaw puzzle missing just one piece, in a recording studio, head tilted curiously.

### 162 組目

- scene-207　TOP LEFT: Tortoise behind a neat row of bright rainbow colored pencils, in a greenhouse, sleepy expression.
- scene-231　TOP RIGHT: Woman in a kimono listening to a very old gramophone with a huge brass horn, in a colorful party hall, unimpressed gaze.
- scene-230　BOTTOM LEFT: Otter at a large polished drum set, caught mid-rehearsal, in an abandoned retro diner, staring into camera.
- scene-87　BOTTOM RIGHT: Gray-haired woman studying a tiny cactus on a chessboard, in a glamorous hotel lobby, eyes wide open.

### 163 組目

- scene-389　TOP LEFT: Owl at a Japanese tea table facing a giant triangular rice ball, on a white sandy beach, a look of complete pride.
- scene-298　TOP RIGHT: Chef in a white hat leaning close to a tiny house of cards trembling on the table, at the foot of Mount Fuji, eyes shut in bliss.
- scene-474　BOTTOM LEFT: Penguin staring at a bright red boxing glove on a silk cushion, in a sunny tatami room, utter confusion.
- scene-512　BOTTOM RIGHT: Woman in a suit face very close to an ancient rotary dial telephone, in a cozy retro kitchen, staring into camera.

### 164 組目

- scene-314　TOP LEFT: Raccoon staring at a tiny yellow toy submarine in a big glass bowl of water, in the middle of a baseball stadium, eyes wide open.
- scene-529　TOP RIGHT: Woman in a lab coat looking up at a bouquet of many floating red balloons, at the foot of Mount Fuji, eyes shut in bliss.
- scene-247　BOTTOM LEFT: Giant panda watching a bright yellow banana on a pristine white pillow, in a recording studio, head tilted curiously.
- scene-715　BOTTOM RIGHT: Adult ballerina in full long sleeved ballet costume with a small blue butterfly resting on the nose, in a greenhouse, sleepy expression.

### 165 組目

- scene-524　TOP LEFT: Polar bear behind a huge pile of bright yellow lemons, in a rustic seaside fishing village, a look of complete pride.
- scene-643　TOP RIGHT: Woman in an apron in a warmly lit cinema facing a giant popcorn bucket, under dramatic light, serious expression.
- scene-198　BOTTOM LEFT: Hedgehog peering past a sandwich with far too many layers, in a sunny tatami room, utter confusion.
- scene-407　BOTTOM RIGHT: Man in a suit examining a plump ripe watermelon wearing dark sunglasses, in a train compartment, eager anticipation.

### 166 組目

- scene-285　TOP LEFT: Shiba Inu sitting in the middle of a circle of alarm clocks with blank faces, on a sunny veranda with lush greenery, unimpressed gaze.
- scene-463　TOP RIGHT: Adult bride in a modest white wedding gown and veil peering over an enormous mountain of spaghetti, in a cozy retro kitchen, staring into camera.
- scene-542　BOTTOM LEFT: Sheep studying a fragile tower of wooden blocks, in a rustic seaside fishing village, a look of complete pride.
- scene-356　BOTTOM RIGHT: Woman with glasses under a shower of large colorful confetti looking up surprised, on a quiet railway platform, head tilted curiously.

### 167 組目

- scene-533　TOP LEFT: Two real white rabbits exchanging glances beneath a huge full autumn moon on a hill in silver grass.
- scene-201　TOP RIGHT: Japanese woman in an elegant kimono gazing at a tiny bird on a cherry blossom branch at eye level, sunny spring.
- scene-734　BOTTOM LEFT: Shiba dog in a red Santa hat curiously inspecting a small wrapped gift by a Christmas tree.
- scene-733　BOTTOM RIGHT: Surprised Japanese elderly man in a charcoal knit sweater at home, almost completely hidden by a giant white Santa beard, tree lights.

### 168 組目

- scene-190　TOP LEFT: Real shaggy alpaca with one pink petal on its nose under a blooming cherry tree in spring sunshine.
- scene-442　TOP RIGHT: Female Japanese florist in an apron with nothing but huge yellow sunflowers in her arms, smiling eyes barely visible above them.
- scene-654　BOTTOM LEFT: Red panda on a maple branch under a red autumn leaf on its forehead.
- scene-469　BOTTOM RIGHT: Adult Japanese woman in summer yukata night festival looking straight at a giant ball of candy floss as big as her head, lanterns behind.

### 169 組目

- scene-84　TOP LEFT: Ginger cat beside a red Japanese paper ogre mask in a tatami room, roasted soy beans on a tray.
- scene-85　TOP RIGHT: Serious Japanese man in office suit holding a very long uncut maki sushi roll in both hands, Setsubun at home.
- scene-624　BOTTOM LEFT: Golden retriever peeking out from behind an enormous carved pumpkin on a porch, golden autumn.
- scene-625　BOTTOM RIGHT: Two serious mature fully clothed Japanese women in black witches hats and black cloaks holding tiny brooms on a Halloween street.

### 170 組目

- scene-328　TOP LEFT: Fluffy white dog on a wet Japanese street, safely wearing four different colored rain boots, overcast.
- scene-410　TOP RIGHT: Fictional Japanese male chef holding giant clear block of ice containing a single cherry in a bright kitchen.
- scene-694　BOTTOM LEFT: Two baby penguins facing a tiny igloo in the middle of a snowy plain, Antarctica.
- scene-717　BOTTOM RIGHT: Older Japanese woman in a red cardigan sitting next to a wooden temple bell holding a tiny hand bell on New Year's eve.
