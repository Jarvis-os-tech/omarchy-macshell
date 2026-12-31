.pragma library

// Curated offline emoji & symbol catalog inspired by WacOS emoji.rs / emoji_dados.rs.
// Zero network access. Each item: [emoji, searchable name/keywords, categoryKey].

var CATEGORIES = [
  { key: "smileys", icon: "😀", labelKey: "emoji.cat.smileys" },
  { key: "nature", icon: "🌿", labelKey: "emoji.cat.nature" },
  { key: "food", icon: "🍕", labelKey: "emoji.cat.food" },
  { key: "activity", icon: "⚽", labelKey: "emoji.cat.activity" },
  { key: "travel", icon: "🚀", labelKey: "emoji.cat.travel" },
  { key: "objects", icon: "💻", labelKey: "emoji.cat.objects" },
  { key: "symbols", icon: "❤️", labelKey: "emoji.cat.symbols" },
  { key: "math", icon: "→", labelKey: "emoji.cat.math" }
]

var EMOJIS = [
  // Smileys & People
  ["😀", "grinning face smile happy", "smileys"],
  ["😁", "beaming grin smiling eyes happy", "smileys"],
  ["😂", "joy laugh tears funny lol", "smileys"],
  ["🤣", "rofl rolling laughing floor funny", "smileys"],
  ["😊", "blush smiling warm happy", "smileys"],
  ["😇", "halo angel innocent good", "smileys"],
  ["😉", "wink flirt playful", "smileys"],
  ["😍", "heart eyes love crush", "smileys"],
  ["🥰", "hearts smiling adorable love", "smileys"],
  ["😘", "kiss blow heart love", "smileys"],
  ["😎", "sunglasses cool chill", "smileys"],
  ["🤓", "nerd glasses geek smart", "smileys"],
  ["🧐", "monocle inspect curious", "smileys"],
  ["🤔", "thinking hmm wonder", "smileys"],
  ["🤨", "raised eyebrow skeptical", "smileys"],
  ["😏", "smirk sly", "smileys"],
  ["😌", "relieved calm peaceful", "smileys"],
  ["😴", "sleepy zzz tired nap", "smileys"],
  ["🥳", "party celebrate birthday", "smileys"],
  ["🤯", "mind blown exploding shocked", "smileys"],
  ["😱", "scream shock fear omg", "smileys"],
  ["😳", "flushed embarrassed", "smileys"],
  ["🥺", "pleading puppy eyes cute", "smileys"],
  ["🥹", "holding back tears touched proud", "smileys"],
  ["😢", "crying sad tear", "smileys"],
  ["😭", "loudly crying sob sad", "smileys"],
  ["😤", "steam triumph frustrated", "smileys"],
  ["😡", "angry mad rage red", "smileys"],
  ["🫠", "melting face awkward hot", "smileys"],
  ["🫡", "salute respect yes sir", "smileys"],
  ["🤫", "shush quiet secret", "smileys"],
  ["😬", "grimace awkward", "smileys"],
  ["🙄", "eye roll whatever", "smileys"],
  ["🤗", "hug warm friendly", "smileys"],
  ["🤖", "robot bot ai machine", "smileys"],
  ["👻", "ghost boo halloween", "smileys"],
  ["💀", "skull dead rip", "smileys"],
  ["👍", "thumbs up yes ok approve good", "smileys"],
  ["👎", "thumbs down no bad disapprove", "smileys"],
  ["👏", "clap applause bravo", "smileys"],
  ["🙌", "raised hands celebrate yay", "smileys"],
  ["🙏", "pray thanks please folded hands", "smileys"],
  ["🤝", "handshake deal agree", "smileys"],
  ["💪", "muscle strong flex", "smileys"],
  ["👋", "wave hello hi bye", "smileys"],
  ["✌️", "peace victory two", "smileys"],
  ["🤞", "crossed fingers luck hope", "smileys"],
  ["👌", "ok perfect nice", "smileys"],
  ["🤙", "call me shaka chill", "smileys"],
  ["🫶", "heart hands love thanks", "smileys"],
  ["👀", "eyes look watch see", "smileys"],
  ["🧠", "brain smart think idea", "smileys"],

  // Animals & Nature
  ["🐶", "dog puppy pet", "nature"],
  ["🐱", "cat kitty pet", "nature"],
  ["🦊", "fox clever animal", "nature"],
  ["🐻", "bear animal", "nature"],
  ["🐼", "panda cute animal", "nature"],
  ["🦁", "lion king wild", "nature"],
  ["🐸", "frog toad green", "nature"],
  ["🐧", "penguin linux tux bird", "nature"],
  ["🦅", "eagle bird fly", "nature"],
  ["🦋", "butterfly nature insect", "nature"],
  ["🐝", "bee honey buzz", "nature"],
  ["🐢", "turtle slow shell", "nature"],
  ["🐬", "dolphin ocean sea", "nature"],
  ["🐙", "octopus ocean tentacles", "nature"],
  ["🌸", "cherry blossom flower sakura spring", "nature"],
  ["🌹", "rose flower love", "nature"],
  ["🌻", "sunflower yellow flower", "nature"],
  ["🌿", "herb leaf green plant", "nature"],
  ["🍀", "clover lucky four leaf", "nature"],
  ["🌳", "tree forest wood", "nature"],
  ["🌲", "evergreen pine tree", "nature"],
  ["🌊", "wave ocean water sea", "nature"],
  ["🔥", "fire flame hot lit", "nature"],
  ["⚡", "lightning bolt zap energy fast", "nature"],
  ["☀️", "sun sunny bright light", "nature"],
  ["🌙", "moon crescent night dark", "nature"],
  ["⭐", "star favorite rating", "nature"],
  ["🌟", "glowing star sparkle bright", "nature"],
  ["✨", "sparkles magic shine new", "nature"],
  ["🌈", "rainbow color prism", "nature"],
  ["❄️", "snowflake cold winter ice", "nature"],
  ["🌧️", "rain cloud weather", "nature"],

  // Food & Drink
  ["☕", "coffee espresso cafe morning", "food"],
  ["🍵", "tea matcha hot drink", "food"],
  ["🍺", "beer mug drink cheers", "food"],
  ["🍷", "wine glass drink", "food"],
  ["💧", "water droplet drink", "food"],
  ["🍎", "apple red fruit mac", "food"],
  ["🍋", "lemon citrus yellow", "food"],
  ["🍓", "strawberry berry fruit", "food"],
  ["🥑", "avocado green healthy", "food"],
  ["🍕", "pizza slice cheese food", "food"],
  ["🍔", "burger hamburger food", "food"],
  ["🌮", "taco mexican food", "food"],
  ["🍣", "sushi japanese fish", "food"],
  ["🍜", "ramen noodles soup bowl", "food"],
  ["🍞", "bread loaf bakery", "food"],
  ["🥐", "croissant pastry french", "food"],
  ["🍩", "donut doughnut sweet", "food"],
  ["🍪", "cookie biscuit sweet", "food"],
  ["🎂", "cake birthday celebration", "food"],
  ["🍫", "chocolate bar candy", "food"],

  // Activities
  ["⚽", "soccer football ball sport", "activity"],
  ["🏀", "basketball hoop sport", "activity"],
  ["🎾", "tennis ball racket", "activity"],
  ["🎮", "game controller gaming video game", "activity"],
  ["🕹️", "joystick arcade retro", "activity"],
  ["🎯", "target bullseye goal focus", "activity"],
  ["🎲", "dice random game", "activity"],
  ["🎧", "headphones music audio listen", "activity"],
  ["🎵", "music note song audio", "activity"],
  ["🎸", "guitar rock music", "activity"],
  ["🎨", "art palette paint design color", "activity"],
  ["🎬", "clapper movie film video", "activity"],
  ["📷", "camera photo picture", "activity"],
  ["🏆", "trophy win award champion", "activity"],
  ["🎉", "party popper confetti celebrate", "activity"],

  // Travel & Places
  ["🚀", "rocket launch ship space fast", "travel"],
  ["✈️", "airplane flight travel", "travel"],
  ["🚗", "car drive auto", "travel"],
  ["🚲", "bicycle bike ride", "travel"],
  ["🚆", "train rail transit", "travel"],
  ["🏠", "house home", "travel"],
  ["🏢", "office building work", "travel"],
  ["🌍", "earth globe world europe africa", "travel"],
  ["🌎", "earth globe world americas", "travel"],
  ["🌏", "earth globe world asia", "travel"],
  ["🗺️", "world map travel", "travel"],
  ["🧭", "compass direction navigate", "travel"],
  ["🏔️", "mountain snow peak", "travel"],
  ["🏝️", "island beach tropical", "travel"],

  // Objects
  ["💻", "laptop computer macbook code", "objects"],
  ["🖥️", "desktop monitor display screen", "objects"],
  ["⌨️", "keyboard typing input", "objects"],
  ["🖱️", "mouse pointer click", "objects"],
  ["📱", "phone smartphone mobile iphone", "objects"],
  ["🔋", "battery power energy", "objects"],
  ["🔌", "plug power charger electric", "objects"],
  ["💡", "light bulb idea tip", "objects"],
  ["🔦", "flashlight torch", "objects"],
  ["🔧", "wrench tool fix settings", "objects"],
  ["🔨", "hammer build tool", "objects"],
  ["⚙️", "gear settings cog config", "objects"],
  ["🧰", "toolbox tools kit", "objects"],
  ["🔒", "lock secure privacy password", "objects"],
  ["🔓", "unlock open access", "objects"],
  ["🔑", "key password token auth", "objects"],
  ["📎", "paperclip attach link", "objects"],
  ["📌", "pushpin pin bookmark", "objects"],
  ["📁", "folder directory files", "objects"],
  ["📄", "document page file text", "objects"],
  ["📝", "memo note write edit", "objects"],
  ["📅", "calendar date schedule", "objects"],
  ["⏰", "alarm clock timer reminder", "objects"],
  ["🔍", "search magnifying glass find", "objects"],
  ["📦", "package box deploy ship", "objects"],
  ["🗑️", "trash bin delete waste", "objects"],
  ["📧", "email mail message inbox", "objects"],
  ["💬", "speech bubble chat message comment", "objects"],
  ["🔔", "bell notification alert", "objects"],
  ["🔕", "muted bell dnd silence", "objects"],
  ["📚", "books library docs read", "objects"],
  ["🧪", "test tube lab experiment", "objects"],
  ["🛡️", "shield security protect", "objects"],

  // Symbols & Hearts
  ["❤️", "red heart love like", "symbols"],
  ["🧡", "orange heart love", "symbols"],
  ["💛", "yellow heart love", "symbols"],
  ["💚", "green heart love", "symbols"],
  ["💙", "blue heart love", "symbols"],
  ["💜", "purple heart love", "symbols"],
  ["🤍", "white heart love", "symbols"],
  ["🖤", "black heart love", "symbols"],
  ["✅", "check mark done yes ok green", "symbols"],
  ["☑️", "checkbox checked tick", "symbols"],
  ["❌", "cross x error wrong no cancel", "symbols"],
  ["⚠️", "warning alert caution", "symbols"],
  ["ℹ️", "info information help", "symbols"],
  ["❓", "question mark help ask", "symbols"],
  ["❗", "exclamation alert important", "symbols"],
  ["🚫", "prohibited ban stop no", "symbols"],
  ["💯", "hundred 100 perfect score", "symbols"],
  ["♻️", "recycle loop eco", "symbols"],
  ["🔗", "link chain url", "symbols"],
  ["🏷️", "tag label price", "symbols"],
  ["🚩", "flag red alert", "symbols"],
  ["⌘", "command cmd mac key", "symbols"],
  ["⌥", "option alt mac key", "symbols"],
  ["⇧", "shift key mac", "symbols"],
  ["⌃", "control ctrl mac key", "symbols"],
  ["©", "copyright symbol", "symbols"],
  ["®", "registered trademark", "symbols"],
  ["™", "trademark", "symbols"],
  ["°", "degree temperature angle", "symbols"],
  ["•", "bullet dot", "symbols"],
  ["—", "em dash", "symbols"],
  ["…", "ellipsis dots", "symbols"],

  // Arrows & Math
  ["→", "right arrow next", "math"],
  ["←", "left arrow back previous", "math"],
  ["↑", "up arrow north", "math"],
  ["↓", "down arrow south", "math"],
  ["↔", "left right arrow swap", "math"],
  ["↗", "north east arrow external open", "math"],
  ["↩", "return enter arrow", "math"],
  ["↻", "refresh reload clockwise", "math"],
  ["±", "plus minus", "math"],
  ["×", "multiply times", "math"],
  ["÷", "divide", "math"],
  ["≠", "not equal", "math"],
  ["≈", "approximately equal", "math"],
  ["≤", "less than or equal", "math"],
  ["≥", "greater than or equal", "math"],
  ["∞", "infinity", "math"],
  ["∑", "sum sigma", "math"],
  ["√", "square root sqrt", "math"],
  ["π", "pi math", "math"],
  ["∆", "delta triangle change", "math"],
  ["$", "dollar usd currency", "math"],
  ["€", "euro eur currency", "math"],
  ["£", "pound gbp currency", "math"],
  ["₹", "rupee inr currency", "math"],
  ["¥", "yen jpy currency", "math"]
]

function filter(rawQuery) {
  var q = String(rawQuery || "").trim().toLowerCase()
  var out = []
  if (!q) {
    for (var i = 0; i < EMOJIS.length; i++) {
      var e = EMOJIS[i]
      out.push({ emoji: e[0], name: e[1], cat: e[2] })
    }
    return out
  }
  var tokens = q.split(/\s+/).filter(function(t) { return t.length > 0 })
  for (var j = 0; j < EMOJIS.length; j++) {
    var item = EMOJIS[j]
    var hay = (item[1] + " " + item[2]).toLowerCase()
    var exact = item[0] === q
    var matched = exact
    if (!matched) {
      matched = true
      for (var k = 0; k < tokens.length; k++) {
        if (hay.indexOf(tokens[k]) < 0) {
          matched = false
          break
        }
      }
    }
    if (matched) out.push({ emoji: item[0], name: item[1], cat: item[2] })
  }
  return out
}

function categoryLabelKey(catKey) {
  for (var i = 0; i < CATEGORIES.length; i++) {
    if (CATEGORIES[i].key === catKey) return CATEGORIES[i].labelKey
  }
  return "tab.emoji"
}
