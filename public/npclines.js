/* ==========================================================================
   npclines.js — what a resident says when the AI is not available (no Worker address yet, offline, Gemini's free limit used up, or a slow answer).
   Pure functions, no DOM, no network: tools/talktest.mjs runs them in Node.

   cannedReply({ npc, player, text, world, first }) -> { say, mood, action }     same shape the Worker returns
     npc     { name, species, traits, needs, doing, friends[] }      what npc.js knows (npcs.info(a))
     player  { name }            world { hour, weather, place }        text = what the player typed       first = first time they talk

   It reads the player's words for an intent (greeting, how are you, where are you going, come with me, thanks, bye, weather, food, ...),
   then answers in character: tired residents yawn, coffee lovers mention coffee, the time of day and the weather colour the reply.
   Zambian touches are light and few: Muli shani (how are you), Bwino (fine), Natotela (thank you), Tukamonana (see you later).
   ========================================================================== */
const rnd = Math.random;
const pick = a => a[(rnd() * a.length) | 0];
const has = (t, re) => re.test(t);

export const MOOD_ICON = { happy: '\u{1F60A}', neutral: '\u{1F642}', sad: '\u{1F622}', excited: '\u{1F929}', annoyed: '\u{1F620}', sleepy: '\u{1F634}', curious: '\u{1F914}' };

const partOfDay = h => h < 5 ? 'night' : h < 12 ? 'morning' : h < 17 ? 'afternoon' : h < 20.5 ? 'evening' : 'night';
const clock = h => { h = ((h % 24) + 24) % 24; const H = Math.floor(h), M = Math.floor((h % 1) * 60); return String(H).padStart(2, '0') + ':' + String(M).padStart(2, '0'); };

/* the strongest need, if any is high */
function topNeed(n = {}) {
  const L = [['tired', n.tired], ['hunger', n.hunger], ['caffeine', n.caffeine], ['social', n.social], ['fun', n.fun], ['shop', n.shop]].filter(x => (x[1] || 0) > 0.65).sort((a, b) => b[1] - a[1]);
  return L.length ? L[0][0] : null;
}
const NEED_LINE = {
  tired: ['*yawns* Sorry, I could do with a nap.', 'I am a bit sleepy, to be honest.'],
  hunger: ['My tummy is rumbling, I need a bite soon.', 'I could really eat something right now.'],
  caffeine: ['I desperately need a coffee. The Daily Cup is calling.', 'Coffee. I need coffee. Then I can talk properly.'],
  social: ['It is so nice to have someone to talk to today!', 'I was hoping to bump into someone.'],
  fun: ['I need some fresh air. Maybe a walk by the lake.', 'I have been indoors too long, I want to stretch my legs.'],
  shop: ['I want to see what is new at the mall.', 'I need to go shopping, I have a list a mile long.']
};

const SAY = {
  greet: p => [`Hey ${p}! Good to see you.`, `Hello ${p}! Lovely to meet you.`, `Oh, hi ${p}! Nice day for a chat.`, `Mwapoleni, ${p}! How is your day going?`, `Well hello there, ${p}!`],
  greetAgain: p => [`${p}! You are back. How have you been?`, `Hey ${p}, good to see you again!`, `Oh, ${p}! I was just thinking about our chat.`],
  how: (mood) => mood === 'tired' ? ['Bwino, just a bit tired. And you?', 'Not bad, a little sleepy. How about you?'] : ['Bwino, thank you! And you, how are you?', 'Pretty good! Muli shani, yourself?', 'Can not complain. How are you doing?'],
  doing: d => [`Right now I am ${String(d || 'just taking it easy').toLowerCase().replace(/^heading/, 'heading').replace(/\.$/, '')}.`, `Not much, ${String(d || 'taking it easy').toLowerCase()}.`],
  name: n => [`I am ${n}. What about you?`, `They call me ${n}!`],
  thanks: ['Natotela to you too! You are kind.', 'Any time! That is what neighbours are for.', 'Aww, thank you!'],
  bye: ['Tukamonana! Take care out there.', 'See you around! Say hi to everyone.', 'Bye for now. Come and find me again!', 'Go well! It was lovely talking.'],
  compliment: ['Aww, stop it, you will make me blush!', 'That is so sweet, thank you!', 'You have made my day, really.'],
  insult: ['Hey, that is not very nice. Let us keep it friendly.', 'Ouch. I will pretend I did not hear that.', 'Let us talk about something nicer, shall we?'],
  joke: ['Why did the penguin cross the road? To get to the other tide. ...I will see myself out.', 'What do you call a rabbit with fleas? Bugs Bunny. Sorry, it is the best I have.', 'I would tell you a joke about the lake, but it might be too deep.'],
  unknown: ['Hmm, tell me more about that.', 'Interesting! I had never thought of it that way.', 'Ha, you say the funniest things.', 'I am not sure what to say to that, but I like talking to you.', 'Mm-hm! Go on, I am listening.', 'That is a good one. What made you think of it?'],
  stay: ['Okay, I will stay right here.', 'Sure, I will get on with my day. Come find me later!'],
  insideVilla: ['The Villa? The big Expensive House? Only its owners get in. It is the talk of the town!'],
  townAbout: ['Chiloz World is a cosy little town: the mall, the Daily Cup, the lake and park, the cabins in the woods, and the market in the square.', 'We have it all: the mall, a coffee shop, the lake, a football ground and the best sunsets in Lusaka.']
};
const WEATHER = {
  clear: ['What a gorgeous clear sky today.', 'Not a cloud in the sky, perfect.'],
  cloudy: ['A bit cloudy, but it is pleasant.', 'Clouds are building up. Might rain later.'],
  overcast: ['Grey skies today. Cosy weather, really.'],
  rain: ['It is raining! I love the sound of it on the roof.', 'Rain! The frogs will be singing tonight.'],
  storm: ['That is some storm! Stay away from the tall trees.', 'Thunder! I do not like it, I will get inside soon.']
};
const PLACE = {
  mall: 'Riverdale Mall is great: three floors, a cinema and a food court. Go and try the escalators!',
  coffee: 'The Daily Cup does a lovely coffee, and the patio is perfect in the afternoon.',
  park: 'The park and lake are my favourite. Walk the stone path round the water, it is beautiful.',
  town: 'The town centre has the market, the clock tower and the church. Always busy.',
  cabins: 'The log cabins in the woods are where a lot of us live. Very peaceful.',
  villa: SAY.insideVilla[0]
};

export function cannedReply({ npc = {}, player = {}, text = '', world = {}, first = true } = {}) {
  const t = String(text || '').toLowerCase().trim(), p = player.name || 'friend', h = Number.isFinite(world.hour) ? world.hour : 12;
  const need = topNeed(npc.needs), tr = npc.traits || {};
  const out = (say, mood = 'neutral', action = 'none') => ({ say: String(say).slice(0, 240), mood, action });

  if (!t || has(t, /^(hi+|hey+|hello+|yo|howdy|hola|sup|good (morning|afternoon|evening|day)|mwapoleni|muli shani|mwashibukeni|morning|evening)\b/)) {
    let s = pick(first ? SAY.greet(p) : SAY.greetAgain(p));
    if (need && rnd() < 0.5) s += ' ' + pick(NEED_LINE[need]);
    else if (first && rnd() < 0.5) s += ' Lovely ' + partOfDay(h) + ', is it not?';
    return out(s, 'happy', 'wave');
  }
  if (has(t, /\b(bye|goodbye|see you|see ya|later|cya|tukamonana|got to go|gotta go|good night|goodnight)\b/)) return out(pick(SAY.bye), 'happy', 'wave');
  if (has(t, /\b(thank|thanks|thx|natotela|cheers|appreciate)\b/)) return out(pick(SAY.thanks), 'happy');
  if (has(t, /\b(stay|stop following|go away|leave me|go on your way|you can go|do your thing)\b/)) return out(pick(SAY.stay), 'neutral');
  if (has(t, /\b(follow me|come with me|walk with me|come along|join me|come with us|let'?s go together|tag along)\b/)) {
    return (tr.homebody || 0) > 0.85 && (npc.needs || {}).tired > 0.6 ? out('I would love to, but I am dreadfully tired. Maybe another time?', 'sleepy') : out(pick(['Sure, lead the way!', 'Why not? I will walk with you.', 'Ee, let us go together!']), 'excited', 'follow_player');
  }
  if (has(t, /\b(coffee|cafe|daily cup|latte|tea)\b/)) return out((need === 'caffeine' ? 'Yes please! ' : '') + PLACE.coffee, 'happy', need === 'caffeine' || has(t, /\b(go|let'?s|come|take)\b/) ? 'go_coffee' : 'none');
  if (has(t, /\b(mall|shop|shopping|riverdale|cinema|movie|store)\b/)) return out(PLACE.mall, 'excited', has(t, /\b(go|let'?s|come|take)\b/) ? 'go_mall' : 'none');
  if (has(t, /\b(park|lake|pond|duck|walk by the water|stroll)\b/)) return out(PLACE.park, 'happy', has(t, /\b(go|let'?s|come|take)\b/) ? 'go_park' : 'none');
  if (has(t, /\b(villa|expensive house|mansion|big house|pool|aquarium)\b/)) return out(pick(SAY.insideVilla), 'curious');
  if (has(t, /\b(cabin|woods|forest)\b/)) return out(PLACE.cabins, 'neutral');
  if (has(t, /\b(town|market|square|church|mosque|school|clinic|football)\b/)) return out(PLACE.town, 'neutral');
  if (has(t, /\b(go home|going home|your home|your house|where do you live|where you live)\b/)) return out(has(t, /\b(go home|going home)\b/) ? 'Good idea, home is calling.' : 'I live in a cosy home not far from here. Everyone in town has one!', 'happy', has(t, /\b(go home|going home)\b/) ? 'go_home' : 'none');
  if (has(t, /\b(weather|rain|raining|sunny|storm|cloud|hot|cold|wind)\b/)) return out(pick(WEATHER[world.weather] || WEATHER.clear), 'neutral');
  if (has(t, /\b(time|what'?s the time|o'?clock|hour)\b/)) return out(`It is about ${clock(h)} now. Lovely ${partOfDay(h)}.`, 'neutral');
  if (has(t, /\b(who are you|your name|what'?s your name|what are you called)\b/)) return out(pick(SAY.name(npc.name || 'a resident')), 'happy');
  if (has(t, /\b(my name|i am|i'?m)\b/) && has(t, /\b(called|name)\b/)) return out(`Nice to meet you, ${p}!`, 'happy');
  if (has(t, /\b(how are you|how'?re you|how r u|how do you do|muli shani|how'?s it going|how have you been|you ok|you good)\b/)) return out(pick(SAY.how(need === 'tired' ? 'tired' : '')) + (need && need !== 'tired' ? ' ' + pick(NEED_LINE[need]) : ''), need === 'tired' ? 'sleepy' : 'happy');
  if (has(t, /\b(what are you doing|what'?s up|what you up to|where are you (going|headed)|where to|what are you up to)\b/)) return out(pick(SAY.doing(npc.doing)), 'neutral');
  if (has(t, /\b(hungry|food|eat|lunch|dinner|breakfast|nshima|snack)\b/)) return out(need === 'hunger' ? 'Do not mention food, my tummy is already complaining! The food court at the mall is great.' : 'Food? Always. The food court at the mall has everything, and the market has fresh veg.', 'excited');
  if (has(t, /\b(tired|sleep|sleepy|bed|nap)\b/)) return out(need === 'tired' ? pick(NEED_LINE.tired) : 'I sleep like a log in my own bed. Nothing beats it.', 'sleepy');
  if (has(t, /\b(love you|you are (great|awesome|nice|cool|amazing|cute|funny|kind)|you'?re (great|awesome|nice|cool|amazing|cute|funny|kind)|i like you|nice to meet)\b/)) return out(pick(SAY.compliment), 'happy');
  if (has(t, /\b(stupid|idiot|dumb|ugly|hate you|shut up|useless)\b/)) return out(pick(SAY.insult), 'annoyed');
  if (has(t, /\b(joke|funny|make me laugh|riddle)\b/)) return out(pick(SAY.joke), 'happy');
  if (has(t, /\b(friend|friends|who do you know|your friends)\b/) && (npc.friends || []).length) return out(`My friends here are ${npc.friends.slice(0, 3).join(', ')}. Say hello if you see them!`, 'happy');
  if (has(t, /\b(this place|this town|chiloz|where am i|what is this place|tell me about)\b/)) return out(pick(SAY.townAbout), 'happy');
  if (has(t, /\?\s*$/)) return out(pick(['Good question! I honestly do not know, but I would love to find out.', 'Hmm, let me think about that one.', 'I wish I knew. Ask someone else in town too!']), 'curious');
  let s = pick(SAY.unknown);
  if (need && rnd() < 0.35) s = pick(NEED_LINE[need]);
  return out(s, rnd() < 0.5 ? 'happy' : 'curious');
}

/* first line when the player walks up and nothing was typed yet */
export function openingLine(args) { return cannedReply(Object.assign({}, args, { text: '' })); }
