// Sample content for the prototype. Edit freely: the bubbles, counts and matching all come from these lists.

// Topics. pal = sky top, sky low, disc, disc marks, far hill, near hill. l2 = heading once the topic is picked.
const TOPICS = {
  travel: { n: 'Travel', l2: 'Which place do you know well?', pal: ['#ffc689', '#fff0d2', '#ef4a30', '#ffd59b', '#1a9aa8', '#0a4f6b'] },
  food:   { n: 'Food', l2: 'What are you good at?', pal: ['#ffdf78', '#fff6d3', '#ff7d1c', '#ffe3ad', '#ee5a34', '#8f2418'] },
  sports: { n: 'Sports', l2: 'Which one do you follow or play?', pal: ['#b5e4fb', '#f1fbd9', '#cfe92c', '#ffffff', '#3bb35d', '#155c36'] },
  ent:    { n: 'Entertain\u00adment', l2: 'What are you into?', pal: ['#ffb9c6', '#ffe9dc', '#24202e', '#ff7f96', '#e63c6c', '#84143f'] },
  home:   { n: 'Home', l2: 'What do you know your way around?', pal: ['#d3ebf0', '#fdf5cf', '#f7a823', '#fff3d0', '#63a357', '#25533a'] },
  tech:   { n: 'Tech', l2: 'What do people ask you to fix?', pal: ['#b3d5ff', '#eef6ff', '#2860f5', '#d5e4ff', '#5790f0', '#17357f'] },
  pets:   { n: 'Pets', l2: 'Who do you live with?', pal: ['#ffdcae', '#fff4e2', '#8a4c2b', '#ffd9ae', '#e8913f', '#7d3d18'] },
  work:   { n: 'Work', l2: 'What have you been through?', pal: ['#c4e8e2', '#fbf7dc', '#f3bf1f', '#6b4c00', '#2f958b', '#0f4748'] }
};
const HOME_PAL = ['#86dcdc', '#fff0c4', '#ff5436', '#ffd9a0', '#12a19b', '#075763'];

// Open questions: sub-topic | aspect | asker | timing | question | detail
const RAW = {
  travel: `
San Juan|Food & drink|Dana|This week|What's the best mofongo near Condado?|Two of us, happy to walk 20 minutes. Somewhere locals actually go.
San Juan|Food & drink|Felix|No rush|Where should I get coffee and something sweet in Old San Juan?|I like a slow morning with a book.
San Juan|Getting around|Hana|This week|Do I need a car if I'm only staying in San Juan?|Four days, one beach day trip maybe.
San Juan|Things to do|Marcus|No rush|Which beach is calm enough for a nervous swimmer?|My mum is 68 and loves the water but not waves.
San Juan|Nightlife|Jo|This week|Where can a beginner go salsa dancing without feeling silly?|I know about three steps.
San Juan|Where to stay|Aisha|No rush|Condado, Ocean Park or Old San Juan for a first visit?|We like walking and quiet nights.
Lisbon|Food & drink|Tom|No rush|Where do people in Lisbon go for grilled fish on a weeknight?|Plain and good beats fancy.
Lisbon|Getting around|Mei|This week|How bad are the hills with a stroller?|Staying near Graça.
Lisbon|Things to do|Ravi|No rush|Sintra or Cascais if I only have one day?|Travelling with a teenager.
Tokyo|Food & drink|Elena|No rush|How do I order at a ticket machine ramen shop?|I don't read any Japanese.
Tokyo|Getting around|Sam|This week|Which area makes the train rides easiest for a first trip?|Six nights, two adults.
Tokyo|Things to do|Grace|No rush|What's a good rainy day in Tokyo that isn't a mall?|I love stationery and old houses.
Mexico City|Food & drink|Luca|This week|Where should I start with street tacos if I have a careful stomach?|Staying in Roma Norte.
Mexico City|Things to do|Yara|No rush|How much time does the anthropology museum really need?|I read every label.
Mexico City|Where to stay|Ben|No rush|Is Coyoacán too far out for a five day trip?|We'd rather have a neighborhood feel.
New York|Food & drink|Noor|This week|Where do you take a friend for one perfect slice?|They're in Brooklyn for one afternoon.
New York|Things to do|Iris|No rush|What's free and lovely in New York in winter?|Cold is fine, crowds less so.
New York|Getting around|Owen|No rush|Best way from JFK to Brooklyn with two suitcases?|Landing around 4 on a Friday.
San Juan|Things to do|Marisol|No rush|What do visitors to San Juan always get wrong?|
Lisbon|Where to stay|Inês|This week|Which part of Lisbon would you never stay in again?|
Tokyo|Food & drink|Kenji|No rush|What did you eat in Tokyo that you still think about?|
Mexico City|Food & drink|Lupita|No rush|Is it rude to ask for less spice at a taco stand?|
New York|Things to do|Andre|No rush|What New York thing is overrated, honestly?|`,
  food: `
Baking|Bread|Dana|No rush|Why is my sourdough sour but never fluffy?|Starter is a year old and doubles in five hours.
Baking|Cakes|Ravi|This week|Can I bake a birthday cake two days early?|Vanilla sponge, buttercream.
Weeknight dinners|Quick meals|Hana|No rush|What do you cook when you have ten minutes and no energy?|Vegetarian if possible.
Weeknight dinners|Picky eaters|Marcus|This week|What dinner won over your picky kid?|Mine lives on plain pasta.
Weeknight dinners|Leftovers|Jo|No rush|What's your best use for too much cooked rice?|I always make double.
Grilling|Meat|Tom|This week|How do you keep chicken thighs juicy on charcoal?|Cooking for 12.
Grilling|Vegetables|Mei|No rush|Which vegetables are actually better on a grill?|Not just corn.
Coffee|At home|Felix|No rush|Is a better grinder really worth it over a better machine?|I make two cups a day.
Coffee|Ordering|Grace|No rush|What should I order if I like coffee but hate bitter?|I usually hide behind oat milk.
Fermenting|Kimchi|Luca|No rush|How do you know when kimchi is ready to eat?|First batch, day three on the counter.
Fermenting|Pickles|Noor|No rush|Why did my pickles go soft?|Used regular cucumbers.
Baking|Bread|Priya|This week|Is it cheating to use a bread machine?|`,
  sports: `
Running|Training|Aisha|This week|How do I start running again after a year off?|Used to do 5 miles easily.
Running|Shoes|Sam|No rush|How do you know when running shoes are done?|They still look fine.
Running|Race day|Elena|This week|What do you eat the morning of a half marathon?|My stomach is touchy.
Basketball|Playing|Ben|No rush|How did you fix a flat jump shot?|I'm 34 and playing pickup.
Basketball|Watching|Iris|No rush|Which team is the most fun for a new fan to follow?|I like passing more than dunks.
Soccer|Coaching kids|Owen|This week|What drills keep six year olds from wandering off?|First time coach, 11 kids.
Soccer|Watching|Yara|No rush|How do I pick a club without just picking a winner?|I want to suffer honestly.
Tennis|Starting out|Dana|No rush|Can you learn tennis from a wall, or do you need lessons first?|There's a free court by my place.
Tennis|Gear|Tom|No rush|Does racket weight matter for a beginner?|My elbow gets sore.
Climbing|Starting out|Mei|This week|What should I know before my first climbing gym visit?|Going alone.
Climbing|Getting better|Felix|No rush|How did you get past the grade you were stuck on?|Six months at the same one.
Running|Training|Theo|No rush|Does everyone secretly hate the first mile?|
Soccer|Watching|Imani|No rush|Can someone explain offside like I'm five?|`,
  ent: `
Movies|Suggestions|Hana|This week|What's a funny movie that three generations can watch?|Ages 9 to 80.
Movies|Going out|Ravi|No rush|Is it odd to go to the cinema alone?|I'd love to, I just never have.
TV|Suggestions|Grace|No rush|What show got better after a rough first season?|I give up too early.
TV|Kids|Marcus|No rush|Which kids' show doesn't drive parents mad?|Mine is four.
Music|Live|Jo|This week|What makes a small gig better than an arena?|Deciding where to spend $60.
Music|Learning|Sam|No rush|Is 40 too late to learn piano?|I can't read music.
Music|Finding new|Noor|No rush|How do you find new music without an algorithm?|I'm stuck in 2012.
Games|Board games|Luca|This week|What board game works for exactly two people?|Under an hour.
Games|Video games|Elena|No rush|What's a good first game for someone who never plays?|For my partner.
Books|Suggestions|Iris|No rush|What book did you finish in one weekend?|Any genre at all.
Books|Habits|Aisha|No rush|How did you get back into reading?|My phone keeps winning.
Movies|Suggestions|Caleb|No rush|Which classic movie did you find boring?|
Music|Learning|Wren|No rush|How long until a new instrument stops sounding awful?|`,
  home: `
Repairs|Plumbing|Ben|This week|My kitchen tap drips at night. Can I fix it myself?|Single lever, about ten years old.
Repairs|Walls|Yara|No rush|How do you patch a doorknob hole in drywall?|Renting, want it invisible.
Garden|Growing food|Owen|No rush|What can I grow on a balcony that gets four hours of sun?|I'd like to eat it.
Garden|Houseplants|Dana|No rush|Why does my fig drop leaves every winter?|It sits near a radiator.
Decorating|Small rooms|Felix|This week|How do you make a tiny bedroom feel calm?|One window, white walls.
Decorating|Color|Mei|No rush|Did you regret a dark colored room?|Thinking deep green.
Cleaning|Stains|Tom|This week|What gets red wine out of a wool rug?|It's two days old, sorry.
Cleaning|Routines|Hana|No rush|What cleaning routine did you actually stick to?|I do nothing, then everything.
Moving|Packing|Grace|This week|What do people always forget when they move?|Two weeks to go.
Moving|New city|Ravi|No rush|How did you make friends in a new city after 30?|I work from home.
Repairs|Plumbing|Dale|This week|Is it normal to be scared of my own water heater?|
Moving|New city|Bea|No rush|How long before a new place felt like home?|`,
  tech: `
Phones|Everyday|Marcus|No rush|How do you keep your phone out of the bedroom?|It's also my alarm.
Phones|Buying|Jo|This week|Is buying a refurbished phone a mistake?|My budget is about $300.
Laptops|Buying|Sam|This week|What laptop would you buy a student today?|Mostly writing, some video.
Laptops|Fixing|Noor|No rush|My laptop fan is always loud. Where do I start?|Four years old.
Photos|Organizing|Elena|No rush|How do you organize 40,000 photos without losing a month?|Three phones' worth.
Photos|Editing|Luca|No rush|What one edit makes phone photos look better?|I don't want filters.
Smart home|Starting out|Iris|No rush|Which smart home thing do you still use a year later?|I'm suspicious of all of it.
Smart home|Privacy|Aisha|No rush|How do you use a doorbell camera without annoying neighbors?|We share a porch.
Learning to code|Starting out|Owen|No rush|What was the first thing you built that made it click?|I keep quitting tutorials.
Learning to code|Career|Yara|This week|Did a small project ever get you a job?|Switching from teaching.
Phones|Everyday|Soren|No rush|Does closing all your apps actually do anything?|`,
  pets: `
Dogs|Training|Ben|This week|How did you stop your dog pulling on the lead?|18 months, very strong, very happy.
Dogs|New puppy|Dana|This week|What do you wish you knew the week before a puppy?|She arrives Saturday.
Dogs|Older dogs|Felix|No rush|How do you keep an old dog happy when walks get short?|He's 13.
Cats|Behavior|Mei|No rush|Why does my cat ignore every bed I buy?|She prefers the box.
Cats|Introductions|Tom|This week|How long did it take two cats to get along?|Day four, some hissing.
Fish|Starting out|Hana|No rush|What size tank is easiest for a beginner?|A kid's bedroom.
Birds|Starting out|Grace|No rush|Are budgies a good pet for an apartment?|Thin walls.
Birds|Garden birds|Ravi|No rush|How do I get birds to visit a new feeder?|Three weeks, one squirrel.
Cats|Behavior|Nadia|No rush|Does my cat know its own name and just not care?|`,
  work: `
Interviews|Preparing|Marcus|This week|How do you talk about being laid off?|First interview is Thursday.
Interviews|Remote|Jo|This week|What makes a video interview go well?|I freeze on camera.
First jobs|Starting out|Sam|No rush|What should I do in the first week of a new job?|First office job ever.
First jobs|Managers|Elena|No rush|How do you ask for feedback without sounding needy?|My boss is quiet.
Freelancing|Clients|Noor|This week|How did you find your first three clients?|Illustrator.
Freelancing|Boundaries|Luca|No rush|What do you say when a client keeps adding things?|I always say yes.
Career change|Deciding|Iris|No rush|How did you know it was time to leave?|Good job, bad Sundays.
Career change|Starting over|Aisha|No rush|What was it like being a beginner again at 40?|Thinking about nursing.
Teams|Meetings|Owen|No rush|Which meeting did you kill, and did anyone notice?|I run too many.
Interviews|Preparing|Omar|This week|What do you wear to an interview when they say casual?|`
};

// Everyone on the app. f = already your friend, s = what they know, up / tr = thumbs up and trolls received.
// Questions above only reach you when the person asking is your friend.
const PEOPLE = [
  { n: 'Aisha', at: 'Philadelphia', s: ['Running', 'Books'], up: 34, tr: 3, f: 1, b: 'Runs on Sundays, reads on trains' },
  { n: 'Ben', at: 'Queens', s: ['Basketball', 'Dogs'], up: 21, tr: 14, f: 1, b: 'Plays pickup, badly and often' },
  { n: 'Dana', at: 'Brooklyn', s: ['Baking', 'Houseplants'], up: 46, tr: 2, f: 1, b: 'Has a sourdough starter with a name' },
  { n: 'Elena', at: 'Boston', s: ['Photos', 'Running'], up: 29, tr: 5, f: 1, b: 'Owns 40,000 photos and no albums' },
  { n: 'Felix', at: 'Portland', s: ['Coffee', 'Climbing'], up: 38, tr: 9, f: 1, b: 'Slow mornings, strong opinions on grinders' },
  { n: 'Grace', at: 'Chicago', s: ['Birds', 'TV'], up: 17, tr: 1, f: 1, b: 'Gives every show three episodes' },
  { n: 'Hana', at: 'Seattle', s: ['Weeknight dinners', 'Movies'], up: 25, tr: 4, f: 1, b: 'Cooks in ten minutes or not at all' },
  { n: 'Iris', at: 'Montclair', s: ['Books', 'New York'], up: 31, tr: 6, f: 1, b: 'Suspicious of smart homes' },
  { n: 'Jo', at: 'Austin', s: ['Music', 'Freelancing'], up: 19, tr: 41, f: 1, b: 'Will answer anything, not always helpfully' },
  { n: 'Luca', at: 'Hoboken', s: ['Fermenting', 'Games'], up: 22, tr: 12, f: 1, b: 'Has kimchi on the counter right now' },
  { n: 'Marcus', at: 'Harlem', s: ['Weeknight dinners', 'TV'], up: 27, tr: 7, f: 1, b: 'Dad of one very picky eater' },
  { n: 'Mei', at: 'San Francisco', s: ['Cats', 'Decorating'], up: 33, tr: 3, f: 1, b: 'Painted one room green, no regrets' },
  { n: 'Noor', at: 'Jersey City', s: ['Freelancing', 'Music'], up: 40, tr: 8, f: 1, b: 'Illustrator, stuck in 2012 musically' },
  { n: 'Owen', at: 'Burlington', s: ['Soccer', 'Garden'], up: 15, tr: 5, f: 1, b: 'Coaches 11 six year olds' },
  { n: 'Ravi', at: 'Washington', s: ['Moving', 'Birds'], up: 24, tr: 2, f: 1, b: 'At war with one squirrel' },
  { n: 'Sam', at: 'Minneapolis', s: ['Running', 'Laptops'], up: 18, tr: 10, f: 1, b: 'First office job ever' },
  { n: 'Tom', at: 'Richmond', s: ['Grilling', 'Tennis'], up: 36, tr: 16, f: 1, b: 'Always cooking for 12' },
  { n: 'Yara', at: 'Denver', s: ['Learning to code', 'Soccer'], up: 28, tr: 4, f: 1, b: 'Reads every museum label' },
  { n: 'Marisol', at: 'San Juan', s: ['San Juan'], up: 41, tr: 1, b: 'Grew up in Santurce and still eats out there every weekend' },
  { n: 'Inês', at: 'Lisbon', s: ['Lisbon'], up: 28, tr: 1, b: 'Has walked every hill in Lisbon with a pram' },
  { n: 'Kenji', at: 'Tokyo', s: ['Tokyo', 'Coffee'], up: 36, tr: 5, b: 'Shows visiting friends around Tokyo most months' },
  { n: 'Lupita', at: 'Mexico City', s: ['Mexico City', 'Grilling'], up: 33, tr: 10, b: 'Has a taco map with 90 pins on it' },
  { n: 'Andre', at: 'Brooklyn', s: ['New York', 'Basketball'], up: 24, tr: 12, b: 'Third generation Brooklyn, plays pickup on Sundays' },
  { n: 'Bea', at: 'Everywhere', s: ['Moving', 'Career change'], up: 52, tr: 0, b: 'Has lived in nine cities and packs in ten minutes' },
  { n: 'Priya', at: 'Leeds', s: ['Baking', 'Fermenting', 'Weeknight dinners'], up: 47, tr: 4, b: 'Bakes before work and feeds a whole street' },
  { n: 'Theo', at: 'Denver', s: ['Running', 'Climbing', 'Tennis'], up: 30, tr: 2, b: 'Coaches a beginners running group' },
  { n: 'Imani', at: 'Atlanta', s: ['Soccer', 'Basketball', 'TV'], up: 22, tr: 11, b: 'Coaches under-8s and never misses a match' },
  { n: 'Caleb', at: 'Glasgow', s: ['Movies', 'Games', 'Books', 'TV'], up: 39, tr: 0, b: 'Runs a tiny film club above a pub' },
  { n: 'Wren', at: 'Nashville', s: ['Music'], up: 26, tr: 0, b: 'Teaches piano to adults who never thought they could' },
  { n: 'Dale', at: 'Ohio', s: ['Repairs', 'Cleaning', 'Garden', 'Decorating'], up: 58, tr: 3, b: 'Has fixed the same old house for 30 years' },
  { n: 'Soren', at: 'Aarhus', s: ['Phones', 'Laptops', 'Photos', 'Smart home', 'Learning to code'], up: 35, tr: 11, b: 'The person the whole family calls' },
  { n: 'Nadia', at: 'Montreal', s: ['Dogs', 'Cats', 'Birds', 'Fish'], up: 44, tr: 9, b: 'Vet tech with two dogs and a rude parrot' },
  { n: 'Omar', at: 'Chicago', s: ['Interviews', 'First jobs', 'Freelancing', 'Teams', 'Career change'], up: 31, tr: 9, b: 'Has hired people for 15 years, and been laid off twice' }
];

// Words that tell us what a new question is about, which sets the background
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
