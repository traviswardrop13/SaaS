// Short, locally composed picture books for the adult editor. The caller supplies
// SonaOriginal.words(brief,catalog). A story cannot change the order or vocabulary
// of those cues, including on the second path. No raw prompt is interpolated.
(function (host) {
  'use strict';
  var common = typeof module === 'object' && module.exports;
  var art = common ? require('./imagine-art.js') : host.SonaImagineArt;
  var own = Object.prototype.hasOwnProperty;
  var labels = {trex:'T-Rex',racecar:'Race Car',fireengine:'Fire Engine',soccer:'Soccer Ball',lightning:'Spark'};
  function name(key) {
    if (typeof key !== 'string' || art.keys.indexOf(key)<0) throw new Error('Choose an illustrated character.');
    return labels[key] || key.charAt(0).toUpperCase()+key.slice(1);
  }

  // Each setting has a place, two lighting cues (the turn and the reveal)
  // and a pair of landscape details. The scene layout depends on the plot.
  var places = {
    space:  ['At Comet Cove','271B60 765EC0','192655 4266AD','5059AE E591A0','🪐','✨'],
    ocean:  ['At Coral Cove','4BCAD8 236BA8','24659D 144878','68DDD6 3173BD','🐚','🌊'],
    forest: ['In Fern Woods','75CFCB 32866E','305A70 226266','FFE698 51B385','🌲','🍄'],
    city:   ['On Glitter Street','7BBAEA 52688E','524572 424587','FFAD96 D86D82','🗼','🏘️'],
    sunset: ['At sunset in Peach Bay','904A89 F9A165','432D71 994596','E67875 FBC885','🌅','🌴'],
    snow:   ['On Frost Hill','6494CA ACDCED','434F97 748BC0','FAACA4 B8DDEC','⛄','❄️'],
    castle: ['At Bell Castle','A785D7 5C79C8','4F458C 2A397E','FAC5A3 769DDF','🏰','👑'],
    farm:   ['In Clover Fields','72C1DA 9EBF56','457BA2 447658','FFE384 97BF51','🌻','🌾'],
    volcano:['By Ember Peak','994888 E6865F','432D63 793953','F59458 F8B861','🌋','🪨'],
    sky:    ['At Cloud Circus','5988DF 93CDFA','414291 637FCE','FFB7A4 8CC9FA','☁️','🌈']
  };

  // Every line below is authored around one practice word in context. Short
  // clauses map the same noun, action or number to different jobs in the story.
  // Columns across the four plots are rescue, mystery, party and race.
  var arrivals = {
    robot:['🤖','A robot beeped for help.','A robot tilted its head.','A robot made confetti.','A robot waved the flag.'],
    raccoon:['🦝','A raccoon pointed up.','A raccoon listened.','A raccoon tied bows.','A raccoon rang the starting bell.'],
    seal:['🦭','A seal looked up.','A seal listened.','A seal clapped.','A seal cheered.'],
    lamp:['💡','A lamp shone up high.','A lamp lit the bell.','A lamp twinkled.','A lamp flashed green.'],
    king:['👑','A king called for help.','A king held his breath.','A king baked a cake.','A king waved a flag.'],
    guitar:['🎸','A guitar went twang!','A guitar fell silent.','A guitar played.','A guitar gave the signal.'],
    foot:['👟','One little foot kicked.','A foot tapped.','A foot kept the beat.','One foot forward. Go!'],
    shell:['🐚','A shell tumbled down.','A shell hummed.','A shell held flowers.','A shell marked the start.'],
    chocolate:['🍫','A chocolate bar fell.','Was there chocolate inside?','A chocolate cake was ready.','The prize was chocolate!'],
    thirty:['⭐','All thirty stars blinked.','They counted to thirty.','They made thirty hats.','All thirty fans cheered.'],
    pumpkin:['🎃','A pumpkin rolled by.','A pumpkin shook.','A pumpkin wore a hat.','A pumpkin marked the start.'],
    bed:['🛏️','A tiny bed tipped.','A doll sat up in bed.','Bows covered the bed.','A bear leaped out of bed.'],
    monkey:['🐒','A monkey pointed up.','A monkey listened.','A monkey made hats.','A monkey yelled go!'],
    noodle:['🍜','A noodle dangled down.','One noodle wiggled.','A noodle made a bow.','A noodle marked the start.'],
    toy:['🧸','A toy bear waved.','A toy bear listened.','A toy bear danced.','A toy bear waved a flag.'],
    deer:['🦌','A deer looked up.','A deer froze.','A deer brought hats.','A deer gave the signal.'],
    volcano:['🌋','A volcano puffed.','The volcano went quiet.','A volcano puffed confetti.','A volcano gave a puff.'],
    zigzag:['⚡','A zigzag flashed.','A zigzag lit up.','A zigzag made a bow.','A zigzag marked the start.'],
    jar:['🫙','A jar tipped over.','A jar began to shake.','Fireflies lit a jar.','A jar held the prize.'],
    rabbit:['🐇','A rabbit pointed up.','A rabbit held one ear high.','A rabbit tied bows.','A rabbit raised the flag.'],
    sun:['🌞','The sun blinked.','Even the sun listened.','The sun lit the dance floor.','The sun winked. Go!'],
    lion:['🦁','A lion let out a yelp.','A lion stopped humming.','A lion blew up balloons.','A lion gave the starting roar.'],
    cat:['🐱','A cat looked up.','A cat twitched one ear.','A cat curled the ribbons.','A cat let out a long meow.'],
    goat:['🐐','A goat jumped up.','A goat stood very still.','A goat brought the hats.','A goat waved the flag.'],
    fish:['🐟','A fish called for help.','A fish popped up to listen.','A fish blew bubble letters.','A fish flicked a fin. Go!'],
    shoe:['👟','A tiny shoe fell from the sky.','A shoe squeaked.','A shoe held fresh flowers.','One last shoe to tie. Go!'],
    cheese:['🧀','A bit of cheese fell from above.','A mouse put down its cheese.','There was a tower of cheese.','The flag looked like cheese!'],
    thumb:['🧤','A mittened thumb pointed up.','One tap with a thumb.','A paper hat fit on one thumb.','A thumb went up. Go!'],
    pig:['🐷','A pig gasped.','A pig perked up both ears.','A pig made tiny pies.','A pig gave the starting snort.'],
    ball:['⚽','A ball dropped from the sky.','A ball stopped bouncing.','A shiny ball spun overhead.','A ball bounced once. Go!'],
    moon:['🌙','The moon waved a warning.','The moon leaned in.','The moon wore a hat.','A wink from the moon. Go!'],
    nose:['🐶','A dog pointed its nose up.','A dog lifted its nose.','A dog balanced a hat on its nose.','A dog tapped a buzzer with its nose.'],
    top:['🔝','A spinning top fell out of the sky.','A top spun quietly.','A top spun on the table.','A top spun to a stop. Go!'],
    dog:['🐶','A dog barked at the sky.','A dog cocked one ear.','A dog handed out little hats.','A dog barked twice. Go!'],
    van:['🚚','A van stopped below.','A van stopped to listen.','A van brought streamers.','A van honked twice. Go!'],
    zebra:['🦓','A zebra called for help.','A zebra pricked up both ears.','A zebra hung striped flags.','A zebra gave the signal.'],
    jam:['🍓','A drop of jam fell from above.','A spoon paused in the jam.','The buns were full of jam.','The flag was red as jam. Go!']
  };
  var turns = {
    rose:['🌹','A rose petal floated up.','A rose petal fluttered.','A rose went on the cake.','They raced past a rose.'],
    river:['🏞️','It drifted over the river.','The river went quiet.','Lights danced on the river.','They reached the river.'],
    sandwich:['🥪','A sandwich flew up too.','A sandwich giggled.','A sandwich wore a hat.','They passed a sandwich stand.'],
    lollipop:['🍭','Up went a lollipop.','A lollipop rolled past.','A lollipop made a wand.','They passed a lollipop cart.'],
    cow:['🐮','A cow pointed up.','A cow listened.','A cow set the table.','A cow cheered.'],
    goose:['🦢','A goose flew up.','A goose tilted its head.','A goose arrived early.','A goose flew ahead.'],
    fork:['🍴','A fork pointed up.','A fork went clink.','Each fork wore a bow.','They came to a fork in the road.'],
    shirt:['🧥','A shirt flapped above.','A shirt sleeve moved.','A shirt sparkled.','A red shirt waved.'],
    chips:['🍟','Even the chips flew up.','Some chips went crunch.','The chips were ready.','They passed a cart of chips.'],
    thorn:['🌹','It missed a thorn.','A thorn tickled the rim.','A thorn held a bow.','They dodged a thorn.'],
    pie:['🥧','A pie floated up too.','A pie bubbled.','The pie smelled good.','They passed a pie shop.'],
    book:['📖','A book flew open.','A book snapped shut.','A book held the guest list.','A book showed the way.'],
    mountain:['🏔️','It floated above a mountain.','A mountain echoed.','Music drifted down the mountain.','They passed a mountain.'],
    nail:['🔨','A nail held the string.','A nail went tap.','A nail held the sign.','A nail held a little sign.'],
    ten:['⭐','It rose ten feet.','They counted to ten.','They blew up ten balloons.','They raced past ten flags.'],
    dinosaur:['🦕','A dinosaur looked up.','A dinosaur listened.','A dinosaur brought cake.','A dinosaur ran beside them.'],
    vegetable:['🥦','A vegetable floated up too.','A vegetable cart rattled.','A vegetable tray was ready.','They zipped past a vegetable stand.'],
    zip:['🧥','They saw a bird zip by.','A jacket went zip.','Time to zip up the gift bag.','They heard a zip.'],
    jacket:['🧥','A jacket flew up.','A jacket sleeve moved.','A jacket sparkled.','A red jacket marked the turn.'],
    rocket:['🚀','The balloon sailed past a rocket.','A rocket rumbled past.','A rocket delivered the last hat.','They zoomed past a rocket.'],
    soap:['🧼','A trail of soap bubbles led up.','A soap bubble popped.','A wind full of soap bubbles blew in.','Soap bubbles flew by.'],
    leaf:['🍃','A leaf spun up after it.','A leaf rustled.','A leaf blew across the table.','A leaf floated by.'],
    key:['🔑','A key swung from the balloon.','A small key jingled.','A golden key turned in the lock.','A golden key marked the last bend.'],
    girl:['🧢','A girl waved from a tower.','A girl heard a squeak.','A girl opened the gate.','A girl waved from the far bank.'],
    fox:['🦊','A fox tried one big jump.','A fox sniffed.','A fox got the last invitation.','A fox waved to them.'],
    ship:['🚢','Even the mast of a ship was too short.','A ship tooted.','A ship brought the guests.','A ship sailed by.'],
    chair:['🪑','Even the tallest chair was too short.','A chair creaked.','One chair was still empty.','A judge leaped out of her chair.'],
    three:['3','Three stars twinkled above.','Three birds chirped.','Three guests tiptoed in.','They flew around three bends.'],
    pizza:['🍕','A slice of pizza floated by.','A pizza sizzled.','The pizza smelled wonderful.','They sped past a pizza shop.'],
    banana:['🍌','A banana floated by.','A banana peel went squish.','The last banana wore a bow.','They zipped past a banana cart.'],
    mouse:['🐭','A mouse tried a tiny jump.','A mouse heard a tiny squeak.','A mouse opened the door.','A mouse pointed ahead.'],
    nest:['🐦','The balloon rose past a nest.','A nest rustled.','A bird brought confetti from its nest.','They sped by a huge nest.'],
    toe:['👟','A tall bird stood on one toe.','A tapping toe went still.','One tiny toe poked through the door.','One toe touched cold water.'],
    duck:['🦆','A duck flapped hard.','A duck gave a quiet quack.','A duck brought the napkins.','A duck pointed with a wing.'],
    violin:['🎻','High above, a violin played.','A violin played one note.','A violin played a little tune.','They heard a violin across the water.'],
    zoo:['🦁','The balloon flew right over the zoo.','A roar came from the zoo.','Guests arrived from the zoo.','They zipped past the zoo.'],
    juice:['🧃','A drop of juice splashed down.','Juice dripped into a cup.','The juice was poured.','They dashed past the juice stand.']
  };
  // Each pair belongs to one decision. Choosing a new path changes what the
  // third word actually does, even when both paths use the same target.
  var helps = {
    sand:['🏖️',
      'The wind lifted a swirl of sand.','A bag of sand held the string.',
      'Tiny tracks crossed the sand.','Even the sand danced inside.',
      'A star drew a heart in the sand.','A jar of sand went swish.',
      'The raft slid off the sand.','A puff of sand flew up.'],
    lock:['🔒',
      'A lock popped off the bubble jar.','A lock clicked open on the kite box.',
      'A tiny lock hung on a tiny door.','The rusty lock began to rattle.',
      'A star turned the lock in the sky.','A little lock went click, click.',
      'The lock on the dock swung open.','A pad shaped like a lock floated by.'],
    cookie:['🍪',
      'It smelled like a warm cookie.','A cookie tin held the string.',
      'A cookie crumb rolled out.','A cookie tin rattled in time.',
      'A star nibbled a cookie.','A cookie tin made a fine drum.',
      'A cookie tin made a fine seat.','A pad looked just like a cookie.'],
    gate:['🚪',
      'A breeze came through the gate.','The string looped over the gate.',
      'A tiny gate swung open.','A little gate began to creak.',
      'A star swung the sky gate wide.','A squeaky gate kept the beat.',
      'They pushed off from the gate.','The first pad sprang up like a gate.'],
    farm:['🚜',
      'A breeze blew in from a farm.','A farm flag showed the way.',
      'A toy farm filled the bell.','It sounded like a farm at dawn.',
      'Stars twinkled over the farm.','A farm goat sang along.',
      'They sailed past a little farm.','A farm duck showed the way.'],
    shower:['💧',
      'A shower of tiny bubbles rose.','The wind blew a shower of leaves.',
      'A shower of crumbs fell out.','A shower of notes rang out.',
      'A shower of stars came down.','A shower of bells jingled.',
      'A cool shower filled the sail.','Up went a shower of drops.'],
    chocolate:['🍫',
      'It smelled like chocolate.','A chocolate box held the string.',
      'A speck of chocolate fell out.','A chocolate tin rattled inside.',
      'Stars dipped their tips in chocolate.','A chocolate tin went boom.',
      'They packed chocolate for the trip.','A chocolate frog bounced too.'],
    thirty:['⭐',
      'It grew as wide as thirty hats.','The tail had thirty bows.',
      'There were thirty tiny crumbs.','The note echoed thirty times.',
      'All thirty stars came to play.','They played thirty quick beats.',
      'They paddled thirty strokes.','The first pad sprang up thirty feet.'],
    pan:['🥣',
      'A round pan held the bubbly mix.','A shiny pan flashed a signal.',
      'A tiny pan tipped over.','A little pan rang like a chime.',
      'A star slid down into a pan.','A pan went clang!',
      'They paddled with a pan.','A pad rang like a pan.'],
    bee:['🐝',
      'A bee helped blow.','A bee flew up to guide it.',
      'A sleepy bee buzzed out.','A bee hummed the same note.',
      'A bee led the stars down.','A bee buzzed the first tune.',
      'A bee flew ahead of them.','A bee showed the next spot.'],
    mug:['🍵',
      'The bubbles rose from a mug.','A mug held the spool of string.',
      'A tiny mug tipped over.','A mug rattled in tune.',
      'A star dipped into a mug.','A spoon tapped a mug.',
      'A mug scooped out the water.','A pad tipped like a mug.'],
    nine:['⭐',
      'It grew as wide as nine hoops.','The tail had nine knots.',
      'They saw nine tiny tracks.','The note echoed nine times.',
      'Down came nine little stars.','They played nine quick notes.',
      'They took nine big strokes.','Up popped nine green pads.'],
    turtle:['🐢',
      'A turtle blew one too.','A turtle held the string.',
      'A toy turtle tumbled out.','A turtle hummed along.',
      'A turtle showed the stars the way.','A turtle tapped a slow beat.',
      'A turtle gave them a push.','A turtle showed how to hop.'],
    desk:['📚',
      'A bubble jar sat on the desk.','A desk drawer held extra string.',
      'There stood a tiny desk.','A tiny desk began to shake.',
      'A star landed on the desk.','A desk became a drum.',
      'A desk drawer made a fine seat.','The pad was as wide as a desk.'],
    volcano:['🌋',
      'It rose like a bubbly volcano.','It sailed over a volcano.',
      'A toy volcano puffed out dust.','A tiny volcano rumbled in tune.',
      'The stars danced over a volcano.','A volcano played the low notes.',
      'They sailed past a volcano.','Up went a volcano of bubbles.'],
    zigzag:['⚡',
      'It rose in a zigzag.','It flew in a zigzag.',
      'Little tracks made a zigzag.','The dust danced in a zigzag.',
      'Stars made a glowing zigzag.','They marched in a zigzag.',
      'They paddled in a zigzag.','The pads made a zigzag.'],
    giraffe:['🦒',
      'A giraffe gave it a nudge.','A giraffe helped it lift off.',
      'A toy giraffe poked out.','A tiny giraffe hummed along.',
      'A giraffe gave the stars a ride.','A giraffe sang the high notes.',
      'A giraffe pushed them off.','Up as high as a giraffe!'],
    rock:['🪨',
      'A smooth rock made a fine step.','A rock held the kite string.',
      'A little rock rolled out.','A rock hummed inside.',
      'A rock began to shine.','A rock made a tiny drum.',
      'A flat rock helped them launch.','A rock made a perfect step.'],
    ring:['💍',
      'A ring made the perfect bubble wand.','A gold ring held the kite string tight.',
      'A ring of fur tickled the rim.','A tiny brass ring began to hum.',
      'A ring of stars answered.','A ring tapped out the beat.',
      'A silver ring held the raft together.','A ring of lily pads floated up.'],
    sock:['🧦',
      'A fuzzy sock made a bubble wand.','A striped sock made a fine kite tail.',
      'A tiny sock poked out.','A note wiggled a sock inside.',
      'A bright star landed in a sock.','A sock puppet led the band.',
      'A big sock made a sail.','A pink sock marked the first pad.'],
    lemon:['🍋',
      'One drop of lemon made it grow.','A lemon yellow kite dipped low.',
      'It smelled like lemon pie inside.','A squeak came from behind a lemon.',
      'One star glowed like a lemon.','A lemon rolled across the piano.',
      'A lemon bobbed along like a tiny boat.','A lemon bounced ahead.'],
    cake:['🍰',
      'A bubble grew as big as a cake.','The kite sailed past a cake shop.',
      'There was a trail of cake crumbs.','A note shook out a cake crumb.',
      'Five stars circled the cake.','The cake candles danced.',
      'A cake tray made a sturdy raft.','The first pad felt soft as cake.'],
    gift:['🎁',
      'A giant bubble floated up like a gift.','A ribbon from a gift made a kite tail.',
      'A gift box wiggled inside.','A note made a gift box dance.',
      'A star dropped a tiny gift.','A gift box made a drum.',
      'A giant gift box kept them afloat.','A gift on a lily pad bounced up.'],
    fan:['🪭',
      'One wave of a fan lifted the bubble.','A fan sent the kite soaring.',
      'A paper fan twitched inside.','The little fan inside began to spin.',
      'One wave of a fan scattered the stars.','A paper fan kept time.',
      'A fan filled the sail.','A fan blew a cool breeze.'],
    shark:['🦈',
      'A shark blew the biggest bubble yet.','A shark towed the kite into the wind.',
      'A toy shark rattled inside.','A toy shark hummed along.',
      'Even a shark could see the glow.','A shark clapped two fins.',
      'A shark gave them a lift.','A shark counted the jumps.'],
    cherry:['🍒',
      'The first bubble was no bigger than a cherry.','A cherry red kite shot up.',
      'Two cherry stems poked out.','A cherry rolled out on the high note.',
      'A red star glowed like a cherry.','A cherry bounced on the drum.',
      'A cherry floated alongside.','A cherry bobbed on the last pad.'],
    thread:['🧵',
      'A loop of thread made a bubble wand.','A spool of thread spun and spun.',
      'A loose thread tickled the rim.','A silver thread buzzed along.',
      'The stars lined up on a golden thread.','A tight thread went twang.',
      'A bit of thread held the sail.','A thread of water leaped up.'],
    pen:['🖊️',
      'A pen drew a loop in the air.','A green pen drew wings on the kite.',
      'A little pen rolled out.','A tiny pen tapped to the tune.',
      'A silver pen drew a path to the stars.','A pen made a fine drumstick.',
      'A pen made a tiny mast.','A pen drew an arrow on the first pad.'],
    bear:['🐻',
      'A bear took a big breath.','A bear held the end of the string.',
      'A toy bear tumbled out.','A toy bear began to hum.',
      'A bear waved the stars closer.','A bear played the bass.',
      'A bear pushed them off.','A bear pointed out the bounciest pad.'],
    milk:['🥛',
      'It shimmered like a drop of milk.','The kite was white as milk.',
      'There was a drop of milk on the rim.','A drop of milk trembled in time.',
      'The sky filled with dots as white as milk.','A milk jug went boom.',
      'Two empty milk jugs kept them afloat.','White as milk, a splash rose up.'],
    net:['🥅',
      'A net made a hundred bubbles.','A net swung below the kite.',
      'A tiny net hung inside.','A note made a net inside sway.',
      'A whole net of stars lit up.','A net full of bells jingled.',
      'A net became a sail.','A net stretched between the pads.'],
    tiger:['🐯',
      'A tiger blew a striped bubble.','A tiger held the reel.',
      'A toy tiger rolled out.','A toy tiger purred along.',
      'A tiger traced a star with one paw.','A tiger played a tune on the keys.',
      'A tiger handed them a paddle.','A tiger showed them how to spring.'],
    door:['🚪',
      'A bubble floated out the door.','The kite swept past an open door.',
      'There was a tiny door inside.','A tiny door squeaked in time.',
      'A door opened in the sky.','The door swung to the beat.',
      'An old door made a fine raft.','One pad was as wide as a door.'],
    vase:['🏺',
      'A bubble rose from a blue vase.','A kite rose from a vase of paper flowers.',
      'A tiny vase rocked back and forth.','A flower in a little vase swayed.',
      'Three little stars filled a vase.','A tall vase went plink.',
      'A floating vase showed the way.','A vase of lilies bobbed nearby.'],
    zipper:['🧥',
      'A bubble clung to a shiny zipper.','A shiny zipper made a sparkly kite tail.',
      'A zipper slid open inside.','A tiny zipper buzzed in tune.',
      'A zipper of stars stretched across the sky.','A jacket zipper went zip.',
      'A zipper closed the gap in the sail.','The pads fit together like a zipper.'],
    jet:['✈️',
      'The bubble climbed past a jet.','The kite flew as fast as a jet.',
      'A toy jet poked out.','A tiny toy jet whistled along.',
      'A jet drew a trail between the stars.','A toy jet played a high note.',
      'A jet of water gave them a push.','A jet of water lifted the first pad.']
  };
  // The closing word belongs to the consequence of the chosen action. These
  // are final sentences, except for the race, where the shared prize follows.
  var endings = {
    sandwich:['🥪',
      'They shared a giant sandwich.','They had a sandwich under the kite.',
      'A sandwich box made a cozy bed.','They sang a silly sandwich song.',
      'Each star got a little sandwich.','The band shared a long sandwich.',
      'They sped past a sandwich stand.','They flew over a sandwich cart.'],
    lollipop:['🍭',
      'One bubble looked like a lollipop.','The kite spun like a lollipop.',
      'The mouse waved a tiny lollipop.','A lollipop bounced to the tune.',
      'A star offered a glowing lollipop.','A lollipop became a shiny baton.',
      'They rounded a lollipop flag.','They soared past a lollipop sign.'],
    cow:['🐮',
      'A cow blew one last bubble.','A cow gave a happy moo.',
      'A cow mooed a soft lullaby.','A cow joined in with a moo.',
      'A cow wore a star on each ear.','A cow danced on two feet.',
      'They waved to a cow on the bank.','Up past a very surprised cow!'],
    goose:['🦢',
      'A goose caught a bubble on its beak.','A goose flew beside the kite.',
      'A goose gave the mouse a soft feather.','A goose honked the last note.',
      'A star rode in on a goose.','A goose led the last dance.',
      'A goose swam right beside them.','They bounced past a flying goose.'],
    fork:['🍴',
      'A fork blew three tiny bubbles.','The tail split like a fork.',
      'A little fork made a fine ladder.','A fork rang out one last note.',
      'A star ate cake with a tiny fork.','A fork tapped the last beat.',
      'They sped past a fork in the river.','They flew over a fork in the path.'],
    shirt:['🧥',
      'A bubble clung to each shirt.','A little shirt became a kite too.',
      'A soft shirt made a cozy bed.','Every shirt button rattled along.',
      'A star landed on each shirt.','Every shirt was covered in glitter.',
      'They waved a shirt like a flag.','A shirt puffed up like a balloon.'],
    chips:['🍟',
      'They shared a bowl of chips.','The kite dipped over a bag of chips.',
      'The mouse liked the soft wood chips.','A bag of chips crinkled in time.',
      'The stars nibbled crunchy chips.','The band took a break for chips.',
      'They sped past a stand selling chips.','Up flew a bag of chips!'],
    thorn:['🌹',
      'The last bubble popped on a thorn.','The kite sailed clear of a thorn.',
      'A thorn held up the tiny roof.','A thorn plucked a little string.',
      'A star lit the tip of a thorn.','A thorn held the last note of music.',
      'They steered clear of a thorn.','They sailed right over a thorn.'],
    pie:['🥧',
      'They shared a slice of bubble pie.','They watched the kite and ate pie.',
      'The mouse curled up in a pie tin.','A pie tin rang out the last note.',
      'The stars brought a moon pie.','The band shared a giant pie.',
      'They sped by a floating pie shop.','They soared over a pie stand.'],
    boat:['⛵',
      'One last bubble carried a toy boat.','The kite waved to a passing boat.',
      'A little toy boat made a snug bed.','A boat tooted along.',
      'The stars floated in a silver boat.','They danced aboard a little boat.',
      'They paddled past a yellow boat.','Up and over a tall sail on a boat!'],
    mountain:['⛰️',
      'A mountain of bubbles rose behind them.','The kite dipped behind a mountain.',
      'The mouse got a mountain of crumbs.','The song echoed off a mountain.',
      'Stars lit up the whole mountain.','They danced up a mountain of pillows.',
      'They rounded a mountain bend.','They rose as high as a mountain.'],
    nail:['🔨',
      'A bubble balanced on a tiny nail.','They hung the kite on a nail.',
      'A nail held up a little welcome sign.','A loose nail tapped along.',
      'A nail held the last silver star.','A tiny nail made the last ping.',
      'They passed a sign on a single nail.','They bounced over a shiny nail.'],
    table:['🪑',
      'Bubbles rolled across the table.','They drew the kite at the table.',
      'The mouse found a tiny table inside.','Every cup on the table sang too.',
      'A star lit up the party table.','They danced around the table.',
      'They passed the judges at a table.','Up past the prize table!'],
    dad:['🧢',
      'A proud dad caught one last bubble.','A smiling dad waved to the kite.',
      'A mouse dad tucked the little one in.','A bird dad whistled along.',
      'A happy dad wore a star for a hat.','A dad showed off a silly dance.',
      'A duck dad cheered from the bank.','Up past a frog dad and his hat!'],
    vegetable:['🥦',
      'A bubble landed in the vegetable patch.','They flew it over a vegetable stand.',
      'The mouse liked the vegetable garden.','A vegetable band joined in.',
      'Each star wore a vegetable hat.','Even the vegetable cart bounced.',
      'They sailed past a vegetable garden.','Up over a vegetable cart!'],
    zip:['🧥',
      'They watched the last bubble zip away.','They saw the kite zip up again.',
      'They watched the mouse zip into bed.','They heard the music zip up high.',
      'They watched the stars zip home.','The last tune made their feet zip.',
      'They felt the raft zip ahead.','They felt the wind zip by.'],
    jacket:['🧥',
      'A bubble hid in a jacket pocket.','A little jacket made a cozy wrap.',
      'A jacket pocket made a cozy bed.','A jacket button tapped along.',
      'Each jacket sparkled with stars.','A shiny jacket spun on the dance floor.',
      'A jacket caught the wind like a sail.','A jacket spread out like wings.'],
    ribbon:['🎀',
      'A ribbon of bubbles floated away.','They tied a ribbon on the kite.',
      'A ribbon made the nest cozy.','A ribbon fluttered to the tune.',
      'A ribbon of stars lit up the sky.','A ribbon danced to the beat.',
      'They sailed under a ribbon.','They bounced over a ribbon.'],
    rain:['🌧️',
      'A little rain came out too!','They slid down a rainbow after the rain.',
      'Soft as rain, the bell began to ring.','It sang as sweetly as summer rain.',
      'Stars fell like golden rain.','The rain kept the beat.',
      'They sailed through a curtain of rain.','They bounced right over the rain.'],
    soup:['🍲',
      'Just in time for warm soup.','A pot of soup was waiting.',
      'It was time for soup.','It sang a silly song about soup.',
      'There was starlight in the soup!','Even the soup danced in its bowl.',
      'They paddled through fog as thick as soup.','They landed just in time for soup.'],
    ladder:['🪜',
      'Nobody needed the ladder after all.','They climbed down a rope ladder together.',
      'The tiny guest climbed down a ladder.','The notes went up and down like a ladder.',
      'The stars made a ladder of light.','Notes danced up a ladder.',
      'They climbed a ladder to the finish line.','They bounced higher than a ladder.'],
    kite:['🪁',
      'A kite waved from high above.','The kite did one last loop.',
      'A kite danced in the breeze.','Its song flew higher than a kite.',
      'A kite wore a tail of stars.','A kite danced to the tune.',
      'A kite towed them over the line.','They soared past a kite.'],
    game:['🎲',
      'Then came a game of bubble tag.','They made a new game of kite tag.',
      'The hiding game was over.','They made a game of singing in turns.',
      'The stars played a game of tag.','The band started a dancing game.',
      'They made a game of paddling together.','They turned the last jump into a game.'],
    fire:['🔥',
      'They curled up by a cozy fire.','They watched the kite glow like fire.',
      'They listened by the fire.','They sang together by the fire.',
      'The stars glowed like a cozy fire.','The fire crackled along.',
      'A golden flag glowed like fire.','Their ribbons flashed like fire.'],
    sheep:['🐑',
      'A sheep offered a fluffy pillow.','A sheep helped fold the kite.',
      'A sheep woke up too.','A sheep added a long, low baa.',
      'A sheep counted every star.','A sheep sang along.',
      'A sheep waved the flag.','They bounced right past a sheep.'],
    chicken:['🐔',
      'A chicken offered a soft feather.','A chicken chased the kite tail.',
      'A chicken answered with a cluck.','A chicken sang the last note.',
      'A chicken counted every star.','A chicken danced on tiptoe.',
      'A chicken cheered them on.','They sailed over a very surprised chicken.'],
    think:['💡',
      '“I think I like bubbles!”','“I think we can fly it again!”',
      '“I think it works!”','“I think it knows our song!”',
      '“I think that star winked!”','“I think my feet know this song!”',
      '“I think we can make it!”','“I think we can fly!”'],
    paint:['🎨',
      'They used paint to make a picture of the ride.','They added gold paint to the kite.',
      'The tiny guest left a trail of paint.','The tune made drops of paint dance.',
      'The stars left dots of gold paint.','Their feet made music in puddles of paint.',
      'They left a streak of blue paint.','They landed in bright red paint.'],
    bus:['🚌',
      'The bubble was as big as a bus.','They waved to a passing bus.',
      'A bus honked back.','A bus joined in with two little beeps.',
      'Stars lit up the whole bus.','A bus honked to the beat.',
      'They sped past a bus.','They jumped as high as a bus.'],
    mom:['💗',
      'Mom caught the last bubble.','Mom helped fold the kite.',
      'Mom heard it all the way home.','Mom sang the last note.',
      'Mom caught a star on her sleeve.','Mom taught everyone a dance.',
      'Mom waved from the far bank.','Mom cheered the last big jump.'],
    nut:['🌰',
      'They split a nut for a snack.','They wound the string around a nut.',
      'Out rolled one last nut.','A little nut rattled along.',
      'One star was as small as a nut.','A nut in a cup kept the beat.',
      'A nut floated across beside them.','They popped up like a nut from a shell.'],
    tooth:['🦷',
      'A tiny tooth shone in a big grin.','The wind whistled past one loose tooth.',
      'A little tooth gleamed in a grin.','One shiny tooth flashed in a smile.',
      'A star twinkled on a tiny tooth.','One little tooth flashed in a grin.',
      'The flag had a picture of a shiny tooth.','A happy grin showed one tiny tooth.'],
    doll:['🧸',
      'A doll got the next bubble ride.','They made a tiny kite for a doll.',
      'Even a sleepy doll sat up.','A doll hummed the last note.',
      'A doll wore a crown of stars.','A doll spun to the song.',
      'A doll waved from the shore.','A doll bounced along behind them.'],
    vest:['🧥',
      'One bubble stuck to a yellow vest.','The kite folded up like a little vest.',
      'The tiny guest straightened its vest.','The notes made every button on a vest hum.',
      'A vest sparkled with stars.','Every button on a bright vest danced.',
      'A judge in a striped vest waved.','They landed beside a judge in a gold vest.'],
    zero:['0',
      'Pop! That left zero bubbles.','The kite traced a big zero.',
      'There were zero guests left inside.','The tune ended with zero quiet notes.',
      'They counted down to zero. Flash!','The band counted down to zero. Boom!',
      'They reached the line as the clock hit zero.','They finished with zero wet toes.'],
    jeep:['🚙',
      'A little jeep gave them a ride home.','A jeep helped pull the kite home.',
      'A jeep gave a friendly beep.','A jeep joined the song with a beep.',
      'A jeep sparkled under the stars.','A jeep honked in time.',
      'A jeep carried the flag.','They leaped right over a jeep.']
  };

  var plots = {
    rescue: {
      title:'A Lift for Little O', left:'Blow a giant bubble', right:'Send up a kite',
      text:[
        'W, H heard a squeak. Q Little O was floating away on a balloon!',
        'Q “How can we reach that high?” asked F.',
        'Q H blew a bubble big enough for Little O to ride.',
        'Pop! Little O landed softly beside F. Q',
        'Q H sent up a kite. Little O hopped on.',
        'F guided Little O safely home. Q'
      ]
    },
    mystery: {
      title:'Why Is the O Bell So Quiet?', left:'Peek inside the bell', right:'Sing to the bell',
      text:[
        'W, H tapped the big O bell. Q Not a single ding!',
        'Q F listened closely. Was that a giggle inside the bell?',
        'H peeked inside. Q A tiny mouse had made a nest in the bell!',
        'F found the mouse a cozy new home. Ding! Q',
        'H sang a high note. Q The bell sang a low one!',
        'The bell had been waiting for a duet. H sang along. Q'
      ]
    },
    party: {
      title:'A O Party for F', left:'Invite the stars', right:'Start a band',
      text:[
        'W, H hung a big O lantern. Q It was a surprise party for F!',
        'Q “Just one more thing,” whispered H. But what?',
        'H waved an invitation at the sky. Q',
        '“Surprise!” F looked up. Q',
        'H started a little band. Q',
        '“Surprise!” F danced all the way in. Q'
      ]
    },
    race: {
      title:'The O Cup', left:'Sail on a raft', right:'Bounce on lily pads',
      text:[
        'W, H and F raced for the O Cup. Q',
        'Q Oh no! The river had washed the bridge away.',
        'H and F built a raft. Q',
        'Q They crossed the line together and shared the O Cup!',
        'Boing! H tried a jump. Q',
        'Q H caught the O Cup in midair. F got the next bounce!'
      ]
    }
  };

  // Small stage props distinct from the cast. Coordinates are inside each
  // prop, so that the reader can scale the whole scene intact for printing.
  var props = {
    balloon:['🎈','rect FFFCDB 47 54 4 46','oval FF4768 50 34 30 33','oval FF9AAA 38 22 7 10','poly EF305F 50 61 40 74 60 74'],
    bubble:['🫧','oval E1FFFF 50 50 48 48','oval 6FE4FF 50 50 45 45','oval 9DA3FC 51 52 41 40','oval BBEFFF 53 45 37 32','oval FFFFFF 28 25 9 5','oval FFFFFF 75 73 4 4'],
    kite:['🪁','poly 3058A0 46 76 68 83 78 98 55 89','poly FF5D60 50 2 96 37 50 82 4 37','poly FFDB55 50 2 50 82 4 37','poly FFA95E 4 37 50 37 50 82','poly 9E64D2 54 91 77 80 73 99'],
    bell:['🔔','oval FEF7C9 50 16 14 15','oval D15B34 50 83 14 16','oval FFCD32 50 45 33 34','poly FFCD32 17 42 83 42 94 80 6 80','rect FF941D 4 74 92 10','oval FFEF92 34 37 7 11'],
    home:['🏡','rect FFB679 17 37 66 56','poly F34572 3 43 50 3 97 43','oval 703B7C 50 66 18 16','rect 703B7C 32 65 36 28'],
    letter:['💌','rect FFF4DA 4 19 92 62','poly FFB774 4 19 50 55 96 19','oval FC5061 50 53 11 11'],
    drum:['🥁','rect EF4F66 4 23 92 56','poly FFD961 4 29 46 29 25 74','poly FFD961 52 29 94 29 73 74','oval BC3A75 50 79 46 10','oval FFE2A6 50 23 46 12','oval FFF7D2 50 20 44 9'],
    cup:['🏆','oval FFF3AA 50 27 49 18','rect E8A243 43 49 14 33','oval FFB723 50 32 33 30','rect FFB723 17 5 66 26','rect 864987 21 78 58 16','rect FFC338 30 72 40 10','oval FFE27B 50 9 35 7'],
    raft:['⛵','rect 63344D 47 2 5 77','poly FFFBDA 43 8 43 61 8 61','poly FF5579 56 3 96 59 56 59','poly FAAA42 0 69 100 69 87 91 14 91','rect 8E437A 0 68 100 6'],
    pad:['🌿','oval 075D7D 50 58 49 17','oval 33CC83 50 48 49 17','poly B6F378 5 46 58 37 48 54'],
    wave:['🌊','oval 399EDA 50 53 49 12','oval 99EFFB 50 44 47 6'],
    flare:['⭐','poly FFDE57 50 0 63 34 100 50 63 65 50 100 36 65 0 50 36 34','oval FFF8CF 46 42 8 12'],
    hat:['🎉','poly F64B6C 50 4 7 86 93 86','poly FDD75D 19 61 61 27 74 53 35 86 7 86','oval FEE777 50 9 9 9','oval FFF7DB 50 86 46 8']
  };
  // For words with no glyph in the VM, draw a small prop with an allowed
  // placeholder. All placements use the same art path as the main cast.
  var specials = {
    '🫙':['🍓','rect EFFFF3 22 20 56 72','rect F45A69 27 33 46 54','rect 267895 18 9 64 16'],
    '🎃':['🍊','rect 548F20 43 4 14 28','oval D75811 50 56 48 32','oval FC781B 50 57 35 35'],
    '🍴':['🥄','rect 46658B 43 6 14 92','poly 46658B 24 5 33 5 33 33 67 33 67 5 76 5 76 47 24 47'],
    '🛏️':['🏠','poly 794633 3 24 11 24 11 65 97 65 97 88 89 88 89 75 3 75','oval FFFFEB 26 49 15 10','rect 50C1DC 11 52 78 14'],
    '🥧':['🍰','oval BA5F1B 50 62 48 30','oval FFD15C 50 50 47 27','oval BD4D21 50 50 35 19'],
    '🔨':['🧲','rect 4A6074 42 20 16 55','poly 4A6074 42 75 58 75 50 96','rect 648CA9 24 10 52 15'],
    '🪭':['🌬️','poly CE554E 5 26 28 9 50 4 72 9 95 26 50 81','poly F9BC62 28 9 72 9 50 81','rect 672B45 46 74 8 20'],
    '🧥':['👒','poly F5AA30 7 11 33 1 50 37 67 1 93 11 78 41 83 93 17 93','rect 694067 48 35 5 58','rect FFE47E 27 54 47 11'],
    '🏺':['💐','poly 71CCFA 22 3 78 3 63 31 91 61 77 94 23 94 9 61 37 31','rect 5A67CF 10 55 80 12','oval F8F9FE 50 9 25 5'],
    '🚪':['🔑','rect B45742 20 2 60 96','rect E48845 25 11 50 77','oval FFFC79 65 53 6 6'],
    '🚙':['🚗'],
    '🪑':['🧸','rect 8E4D39 15 8 16 85','rect 8E4D39 70 49 15 44','rect F0B340 14 37 74 17'],
    '🦷':['😄','poly FFFAF0 7 26 17 6 48 13 84 6 96 26 72 95 49 56 26 95','oval DEECFA 29 23 9 5'],
    '0':['🔵','oval FFFFEB 50 50 37 47','oval 8451EE 50 50 30 42','oval FFFFEB 50 50 16 26'],
    '3':['⭐','oval FFDC46 18 65 15 15','oval FFF9BA 50 26 15 15','oval FFDC46 82 65 15 15'],
    '🧃':['🍊','rect F25A7D 58 5 8 48','poly FCF2DD 16 24 84 24 72 97 28 97','poly FFA142 22 42 78 42 67 90 33 90'],
    '🖊️':['✏️','poly 43377B 4 97 34 85 88 31 68 11 15 67','poly EF914B 12 85 35 76 21 63'],
    '🔝':['🪀','rect 993378 44 2 12 93','poly F35681 5 25 95 25 82 61 50 86 18 61','rect FFE13C 12 40 76 14'],
    '🥅':['🧺','oval A3CDFF 44 37 41 34','oval E8FFFF 43 25 36 19','poly B16325 49 45 64 43 99 89 90 97']
  };

  // [role, x, y, diameter]. A fresh spread for each story beat. Keep the hero
  // id stable on every page for local portrait art.
  var layouts = {
    rescue:[
      [['hero',26,67,40],['balloon',70,21,35],['object',70,49,31],['cue',48,73,19]],
      [['hero',23,60,35],['friend',56,63,35],['🎈',85,17,26],['object',85,39,22],['cue',38,24,22]],
      [['hero',22,67,38],['bubble',58,40,40],['object',58,40,25],['cue',80,70,23],['🫧',40,41,12]],
      [['hero',18,60,31],['friend',79,63,37],['object',47,70,33],['🫧',60,23,15],['cue',29,24,22]],
      [['hero',29,69,34],['kite',65,43,40],['object',65,20,26],['cue',77,75,21],['✨',44,37,16]],
      [['hero',79,64,37],['kite',44,25,33],['object',48,65,31],['cue',19,65,25],['🎀',61,39,13]]
    ],
    mystery:[
      [['hero',22,61,40],['bell',67,56,40],['object',67,50,21],['cue',45,76,19]],
      [['hero',79,64,37],['friend',26,69,35],['bell',45,27,38],['cue',56,77,22]],
      [['hero',29,65,40],['bell',72,28,39],['🐭',72,56,23],['cue',54,71,20],['🌿',72,69,18]],
      [['hero',77,63,38],['home',22,60,39],['🐭',22,67,16],['bell',48,31,32],['cue',47,78,24],['🎶',66,23,18]],
      [['hero',23,61,40],['bell',76,60,37],['cue',50,76,22],['🎵',43,37,17],['🎶',59,26,20]],
      [['hero',27,63,38],['friend',74,65,36],['bell',53,32,33],['cue',51,74,17],['🎶',29,26,18],['🎵',82,29,18]]
    ],
    party:[
      [['hero',27,66,38],['flare',65,32,40],['object',65,32,28],['cue',70,73,25],['🎈',44,21,18],['🎈',84,35,15]],
      [['hero',60,66,40],['hat',60,46,23],['cue',26,66,26],['🎁',86,69,18],['🎀',32,23,16]],
      [['hero',23,71,38],['letter',43,43,23],['flare',61,23,30],['flare',85,35,26],['cue',63,70,26],['✨',24,24,17]],
      [['hero',76,69,36],['friend',28,61,39],['cue',52,71,21],['flare',58,27,32],['flare',28,23,18],['flare',81,33,16]],
      [['hero',25,64,39],['drum',48,67,32],['cue',80,56,28],['🎵',41,28,19],['🎶',65,26,15]],
      [['hero',18,66,32],['friend',54,47,40],['drum',38,77,23],['cue',78,70,23],['🎉',26,26,20],['🎶',78,26,20]]
    ],
    race:[
      [['hero',21,67,36],['friend',50,68,34],['🏆',78,52,36],['object',78,29,23],['cue',37,23,22]],
      [['hero',20,53,34],['friend',46,55,33],['wave',78,72,40],['wave',55,83,29],['cue',68,33,22],['🏁',91,46,18]],
      [['wave',56,78,40],['wave',30,83,31],['raft',49,59,40],['hero',27,54,31],['friend',69,55,28],['cue',72,19,20]],
      [['hero',18,62,34],['friend',76,68,35],['cup',48,65,40],['cue',32,23,20],['🏁',73,26,24],['✨',54,32,16]],
      [['pad',20,76,34],['pad',54,67,38],['pad',82,76,27],['hero',50,31,40],['friend',22,54,26],['cue',78,42,21]],
      [['hero',43,33,38],['cup',64,36,26],['friend',25,66,33],['pad',50,78,34],['cue',81,72,24],['🏁',82,24,19]]
    ]
  };

  function picture(plan, index, cue) {
    var place=places[plan.setting], layout=layouts[plan.plot][index];
    var lighting = index===0 ? 1 : index===1 || index===4 ? 2 : index===2 ? 1 : 3;
    var head=['scene '+place[lighting]], detail=[];
    function put(id,icon,x,y,size,fx) {
      head.push(['put',id,icon,x,y,size,fx].join(' '));
    }
    function prop(id,shapes,x,y,size,fx) {
      put(id,shapes[0],x,y,size,fx);
      shapes.slice(1).forEach(function(line){detail.push('draw '+id+' '+line);});
    }
    // Background emblems follow the landscape and never cover foreground art.
    put('place',place[4],index%2?12:89,15,18,'still');
    put('edge',place[5],index%2?91:9,88,13,'still');
    layout.forEach(function (piece,k) {
      var key=piece[0],x=piece[1],y=piece[2],size=piece[3],id='p'+k;
      if (key==='hero'||key==='friend'||key==='object') {
        var actor=art.draw(plan[key],key,x,y,size,key==='hero'?plan.color:undefined);
        head.push(actor[0].replace(/ still$/,key==='object'?' still':' bob'));
        detail=detail.concat(actor.slice(1));
      } else if (key==='cue') {
        if (own.call(specials,cue)) prop('cue',specials[cue],x,y,size,'pulse');
        else put('cue',cue,x,y,size,'pulse');
      } else if (own.call(props,key)) {
        prop(id,props[key],x,y,size,key==='flare'?'pulse':'still');
      } else {
        put(id,key,x,y,size,key==='🎵'||key==='🎶'?'drift':'bob');
      }
    });
    return head.concat(detail).join('\n');
  }

  function create(plan,words) {
    var kinds=['rescue','mystery','party','race'];
    if (!plan || typeof plan.setting!=='string' || !own.call(places,plan.setting) ||
        kinds.indexOf(plan.plot)<0 || plan.hero===plan.friend || plan.hero===plan.object || plan.friend===plan.object ||
        (plan.color!==undefined && (typeof plan.color!=='string' || (plan.color!==''&&!/^[0-9a-f]{6}$/i.test(plan.color))))) {
      throw new Error('Choose a story, three different subjects and a place.');
    }
    var bank=[arrivals,turns,helps,endings];
    if (!Array.isArray(words) || (words.length!==4 && words.length!==6) ||
        !bank.every(function (b,i) {return typeof words[i]==='string' && own.call(b,words[i]);}) ||
        (words.length===6 && (words[2]!==words[4] || words[3]!==words[5]))) {
      throw new Error('Use the four assigned story words.');
    }
    // A proper name containing the assigned word would take the reader's
    // highlight away from its sentence. Use a consistent nickname throughout.
    var nicknames={robot:'Bolt',shark:'Fin',pizza:'Slice',fireengine:'Siren',soccer:'Goalie',turtle:'Shelly',bee:'Buzz'};
    function cast(key) {
      var label=name(key);
      if (own.call(nicknames,key) && label.toLowerCase().split(' ').some(function (w) {return words.indexOf(w)>=0;})) {
        return nicknames[key];
      }
      return label;
    }
    var who={H:cast(plan.hero),F:cast(plan.friend),O:cast(plan.object),W:places[plan.setting][0]};
    var plot=plots[plan.plot],col=kinds.indexOf(plan.plot);
    function fill(s) {
      return s.replace(/\b[HFOW]\b/g,function(k){return who[k];}).replace(/^A ([AEIO])/,'An $1');
    }
    return {
      title:fill(plot.title),left:plot.left,right:plot.right,
      pages:plot.text.map(function(pattern,i){
        var beat=i<4?i:i-2;
        var row=bank[beat][words[beat]];
        var line=1+(i<2?col:2*col+(i>=4?1:0));
        return {text:fill(pattern).replace('Q',row[line]),script:picture(plan,i,row[0])};
      })
    };
  }
  var api={create:create};
  if (common) module.exports=api;
  else host.SonaImagineBook=api;
})(typeof window==='object' ? window : globalThis);
