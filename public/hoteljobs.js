/* hoteljobs.js — residents who work at the JOKACHI Grand. npc.js gives each one a post (they stay on shift and can still be talked to).
   Points are [u, v] in the hotel's building frame (u = metres south of the north wall, v = metres east of the front wall; outside is v < 0 or v > 24).
   floor = null means outside on the ground. Two or more points = they walk that round. face = which way they stand: n s e w. */
import { HOTEL, HOTEL_B } from './config.js';

const SHIFTS = [
  { who: 3,  title: 'Receptionist',    floor: 0, face: 'n', pts: [[40.4, 6]], hello: 'Welcome to the JOKACHI Grand! Use the Reception button and I will sort you a room.' },
  { who: 8,  title: 'Doorman',         floor: null, face: 'w', pts: [[28.6, -1.2]], hello: 'Good day! Mind the fountain, people keep making wishes and falling in.' },
  { who: 13, title: 'Bartender',       floor: 0, face: 'e', pts: [[49.5, 9.2], [55.5, 9.2]], hello: 'Pull up a stool. The munkoyo is cold and my gossip is warm.' },
  { who: 17, title: 'Head chef',       floor: 0, face: 'w', pts: [[49, 2.4], [55.5, 2.4]], hello: 'Careful, hot pans! Sit in the restaurant and order, I do not do takeaway through the kitchen.' },
  { who: 22, title: 'Waiter',          floor: 0, face: 'e', pts: [[44.5, 13.4], [48.2, 13.4], [48.2, 18.7], [53.7, 18.7], [59, 18.7], [53.7, 18.7], [53.7, 13.4]], hello: 'Table for one? Take any chair and I will pretend I was not busy.' },
  { who: 27, title: 'Spa therapist',   floor: 0, face: 'w', pts: [[3.9, 5.2]], hello: 'You look tense. Massage beds are right there, and the hot tub is warm.' },
  { who: 30, title: 'Gym trainer',     floor: 0, face: 'e', pts: [[2, 19.4], [10, 19.4]], hello: 'Treadmill or weights? "Just looking" is not a workout.' },
  { who: 35, title: 'Housekeeper',     floor: 1, face: 's', pts: [[2, 12], [58, 12]], hello: 'Fresh towels on floor one. Please do not jump on my beds.' },
  { who: 40, title: 'Housekeeper',     floor: 2, face: 'n', pts: [[58, 12], [2, 12]], hello: 'Floor two is spotless. Keep it that way, my friend.' },
  { who: 44, title: 'Butler',          floor: 3, face: 's', pts: [[26, 12], [44, 12]], hello: 'The presidential suite is this way. The jacuzzi is already bubbling.' },
  { who: 49, title: 'Lifeguard',       floor: null, face: 'w', pts: [[29, 47.2]], hello: 'No running by the pool. I have a whistle and I am emotionally ready to use it.' },
  { who: 52, title: 'Pool waiter',     floor: null, face: 'w', pts: [[9, 31], [47, 31]], hello: 'Lie on a lounger and enjoy. You came for the beach, behave like it.' },
  { who: 57, title: 'Gardener',        floor: null, face: 's', pts: [[68, 12], [78, 12], [78, 22], [68, 22]], hello: 'These flowers took me months. Step around them, please.' }
];
const FACE = { n: Math.PI, s: 0, e: Math.PI / 2, w: -Math.PI / 2 };

export function hotelShifts() {
  return SHIFTS.map(s => {
    const pts = s.pts.map(([u, v]) => ({ x: HOTEL_B.x0 + v, z: HOTEL_B.z0 + u }));
    return { who: s.who, title: s.title, hello: s.hello, pts, face: FACE[s.face], y: s.floor === null ? HOTEL.y : HOTEL.y + 0.15 + 3.8 * s.floor, indoor: s.floor !== null };
  });
}
