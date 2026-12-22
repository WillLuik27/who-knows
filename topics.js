// Topics. pal = sky top, sky low, disc, disc marks, far hill, near hill. l2 = heading once the topic is picked.
const TOPICS = {
  travel: { n: 'Travel', l2: 'Which place do you know well?', pal: ['#ffc689', '#fff0d2', '#ef4a30', '#ffd59b', '#1a9aa8', '#0a4f6b'] },
  food:   { n: 'Food', l2: 'What are you good at?', pal: ['#ffdf78', '#fff6d3', '#ff7d1c', '#ffe3ad', '#ee5a34', '#8f2418'] },
  sports: { n: 'Sports', l2: 'Which one do you follow or play?', pal: ['#b5e4fb', '#f1fbd9', '#cfe92c', '#ffffff', '#3bb35d', '#155c36'] },
  ent:    { n: 'Entertain\u00adment', l2: 'What are you into?', pal: ['#ffb9c6', '#ffe9dc', '#24202e', '#ff7f96', '#e63c6c', '#84143f'] },
  home:   { n: 'Home', l2: 'What do you know your way around?', pal: ['#d3ebf0', '#fdf5cf', '#f7a823', '#fff3d0', '#63a357', '#25533a'] },
  tech:   { n: 'Tech', l2: 'What do people ask you to fix?', pal: ['#b3d5ff', '#eef6ff', '#2860f5', '#d5e4ff', '#5790f0', '#17357f'] },
  pets:   { n: 'Pets', l2: 'Who do you live with?', pal: ['#ffdcae', '#fff4e2', '#8a4c2b', '#ffd9ae', '#e8913f', '#7d3d18'] },
  work:   { n: 'Work', l2: 'What have you been through?', pal: ['#c4e8e2', '#fbf7dc', '#f3bf1f', '#6b4c00', '#2f958b', '#0f4748'] },
  any:    { n: 'Anything', l2: 'Anything goes', pal: ['#86dcdc', '#fff0c4', '#ff5436', '#ffd9a0', '#12a19b', '#075763'] }
};
const HOME_PAL = ['#86dcdc', '#fff0c4', '#ff5436', '#ffd9a0', '#12a19b', '#075763'];

// Words that point a new question at the right place
const HINTS = {
  'travel/San Juan': 'puerto rico mofongo condado santurce ocean park isla verde rican',
  'travel/Lisbon': 'portugal portuguese sintra pastel nata alfama',
  'travel/Tokyo': 'japan japanese ramen shibuya shinjuku kyoto sushi',
  'travel/Mexico City': 'mexico cdmx roma condesa coyoacan tacos taco',
  'travel/New York': 'nyc brooklyn manhattan queens subway bagel pizza',
  'travel/': 'trip travel flight hotel visit visiting vacation airport itinerary beach',
  'food/Baking': 'bake cake bread sourdough cookies oven dough', 'food/Weeknight dinners': 'dinner cook recipe meal rice pasta', 'food/Grilling': 'grill bbq charcoal steak barbecue', 'food/Coffee': 'espresso latte grinder beans', 'food/Fermenting': 'kimchi pickles kombucha',
  'sports/Running': 'run marathon 10k 5k jog', 'sports/Basketball': 'nba hoops shot', 'sports/Soccer': 'football goalkeeper', 'sports/Tennis': 'racket serve pickleball', 'sports/Climbing': 'climb bouldering',
  'ent/Movies': 'movie film cinema watch', 'ent/TV': 'show series season episode', 'ent/Music': 'song concert guitar piano band gig', 'ent/Games': 'game playstation switch xbox', 'ent/Books': 'book novel read author',
  'home/Repairs': 'fix leak plumber drill wall toilet tap broken', 'home/Garden': 'plant plants tomatoes balcony lawn', 'home/Decorating': 'paint sofa room lamp', 'home/Cleaning': 'clean stain laundry smell', 'home/Moving': 'move movers apartment boxes',
  'tech/Phones': 'phone iphone android', 'tech/Laptops': 'laptop macbook computer', 'tech/Photos': 'photo camera pictures backup', 'tech/Smart home': 'smart thermostat speaker doorbell', 'tech/Learning to code': 'code coding python programming',
  'pets/Dogs': 'dog puppy leash', 'pets/Cats': 'cat kitten litter', 'pets/Fish': 'fish aquarium tank', 'pets/Birds': 'bird parrot budgie feeder',
  'work/Interviews': 'interview resume recruiter', 'work/First jobs': 'job boss office manager', 'work/Freelancing': 'client freelance invoice', 'work/Career change': 'career quit switch', 'work/Teams': 'team meeting meetings coworker'
};
