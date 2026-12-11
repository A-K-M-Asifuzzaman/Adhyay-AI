import json, unicodedata
S,C,I="supported","contradicted","insufficient"
rows=[]
def add(lang, cat, ev, claim, label):
    rows.append({"id":f"x{len(rows)+1:03d}","lang":lang,"category":cat,"evidence":ev if isinstance(ev,list) else [ev],"claim":claim,"label":label})
# ---------------- English ----------------
E="A magnet attracts iron and nickel but does not attract copper."
add("en","subset",E,"Magnets attract nickel.",S)
add("en","negation",E,"A magnet attracts copper.",C)
add("en","negation",E,"A magnet does not attract iron.",C)
add("en","quantifier",E,"A magnet attracts all metals.",C)
add("en","entity_substitution",E,"A magnet attracts cobalt.",I)
E="The human heart has four chambers: two atria and two ventricles."
add("en","subset",E,"The heart has two ventricles.",S)
add("en","numeric",E,"The human heart has three chambers.",C)
add("en","paraphrase",E,"There are four chambers in the human heart.",S)
add("en","numeric",E,"The heart has two atria and three ventricles.",C)
add("en","added_detail",E,"The human heart beats about 70 times a minute.",I)
add("en","multi_claim",E,"The human heart has four chambers, and it pumps blood to the lungs and the body.",I)
E="Water boils at 100 degrees Celsius at sea level."
add("en","numeric",E,"Water boils at 90 degrees Celsius at sea level.",C)
add("en","unit",E,"Water boils at 100 degrees Fahrenheit at sea level.",C)
add("en","conditional",E,"Water boils at 100 degrees Celsius on a mountain top.",I)
add("en","unit_format",E,"At sea level, water boils at 100 °C.",S)
add("en","entity_substitution",E,"Water freezes at 100 degrees Celsius at sea level.",C)
E="Bangladesh became independent in 1971 after the Liberation War."
add("en","numeric",E,"Bangladesh became independent in 1952.",C)
add("en","temporal",E,"Bangladesh became independent before the Liberation War.",C)
add("en","paraphrase",E,"After the Liberation War, Bangladesh became independent in 1971.",S)
add("en","added_detail",E,"Bangladesh became independent on 16 December 1971.",I)
E="Sound travels faster in water than in air."
add("en","comparative",E,"Sound travels faster in air than in water.",C)
add("en","comparative",E,"Sound travels slower in water than in air.",C)
add("en","comparative_converse",E,"Sound travels slower in air than in water.",S)
add("en","negation",E,"Sound does not travel faster in water than in air.",C)
add("en","entity_substitution",E,"Sound travels faster in steel than in water.",I)
E="When ice is heated, it melts and becomes liquid water."
add("en","paraphrase",E,"Heated ice melts into liquid water.",S)
add("en","quantifier",E,"Ice melts only when it is heated.",I)
add("en","negation",E,"When ice is heated, it does not melt.",C)
E="Deforestation causes soil erosion and loss of habitat."
add("en","causal_reversal",E,"Soil erosion causes deforestation.",C)
add("en","paraphrase",E,"Loss of habitat is caused by deforestation.",S)
add("en","added_detail",E,"Deforestation causes floods.",I)
add("en","multi_claim",E,"Deforestation causes soil erosion, loss of habitat and climate change.",I)
add("en","synonym",E,"Deforestation leads to soil erosion.",S)
E="If a plant gets no sunlight, it cannot make food by photosynthesis."
add("en","conditional",E,"A plant can make food by photosynthesis without sunlight.",C)
add("en","conditional",E,"A plant gets no sunlight.",I)
add("en","paraphrase",E,"Without sunlight, a plant cannot make food by photosynthesis.",S)
add("en","double_negation",E,"It is not true that a plant without sunlight cannot make food by photosynthesis.",C)
add("en","synonym",E,"A plant without sunlight is not able to make food by photosynthesis.",S)
E="Most insects have six legs."
add("en","numeric",E,"All insects have eight legs.",C)
add("en","quantifier",E,"All insects have six legs.",I)
add("en","paraphrase",E,"Six legs are found on most insects.",S)
add("en","quantifier",E,"No insects have six legs.",C)
E="Copper is a good conductor of electricity, while rubber is a poor conductor."
add("en","entity_substitution",E,"Rubber is a good conductor of electricity.",C)
add("en","antonym",E,"Copper is a poor conductor of electricity.",C)
add("en","paraphrase",E,"Rubber conducts electricity poorly.",S)
add("en","paraphrase",E,"Copper conducts electricity well.",S)
add("en","added_detail",E,"Copper is the best conductor of electricity.",I)
E="The Moon takes about 27 days to orbit the Earth."
add("en","swap",E,"The Earth takes about 27 days to orbit the Moon.",C)
add("en","numeric",E,"The Moon takes about 72 days to orbit the Earth.",C)
add("en","unit",E,"The Moon takes about 27 hours to orbit the Earth.",C)
add("en","synonym",E,"It takes the Moon roughly 27 days to go around the Earth.",S)
add("en","quantifier",E,"The Moon takes exactly 27 days to orbit the Earth.",I)
E="Half of 10 is 5, and a quarter of 20 is 5."
add("en","numeric",E,"A quarter of 20 is 4.",C)
add("en","number_words",E,"One half of ten is five.",S)
add("en","numeric",E,"Half of 10 is 4.",C)
E="The Padma River flows into the Bay of Bengal after joining the Meghna."
add("en","temporal",E,"The Padma River flows into the Bay of Bengal before joining the Meghna.",C)
add("en","swap",E,"The Meghna flows into the Padma after joining the Bay of Bengal.",C)
add("en","added_detail",E,"The Padma River is the longest river in Bangladesh.",I)
add("en","paraphrase",E,"After joining the Meghna, the Padma flows into the Bay of Bengal.",S)
E="Plants absorb carbon dioxide and release oxygen during the day."
add("en","swap",E,"Plants absorb oxygen and release carbon dioxide during the day.",C)
add("en","temporal",E,"Plants release oxygen during the night.",I)
add("en","synonym",E,"During the day, plants take in carbon dioxide.",S)
E=["Bones protect the brain and the heart.","The skull protects the brain."]
add("en","multi_claim",E,"The skull protects the brain and the ribs protect the heart.",I)
add("en","multi_quote",E,"The skull protects the brain, and bones protect the heart.",S)
add("en","swap",E,"The skull protects the heart, not the brain.",C)
E="Salt dissolves in water but sand does not."
add("en","negation",E,"Sand dissolves in water.",C)
add("en","negation",E,"Sand does not dissolve in water.",S)
add("en","negation",E,"Salt does not dissolve in water.",C)
add("en","synonym",E,"Salt is soluble in water.",S)
add("en","synonym",E,"Sand is soluble in water.",C)
E="Rubber is not a good conductor of electricity."
add("en","double_negation",E,"It is not true that rubber is a good conductor of electricity.",S)
E="The Sundarbans covers about 10,000 square kilometres."
add("en","number_format",E,"The Sundarbans covers about 10000 square kilometres.",S)
add("en","numeric",E,"The Sundarbans covers about 1,000 square kilometres.",C)
add("en","unit",E,"The Sundarbans covers about 10,000 square miles.",C)
E="About 70 percent of the Earth's surface is covered by water."
add("en","unit_format",E,"About 70% of the Earth's surface is covered by water.",S)
add("en","numeric",E,"About 30 percent of the Earth's surface is covered by water.",C)
add("en","entity_substitution",E,"About 70 percent of the Earth's surface is covered by land.",C)
E="Tadpoles grow legs before they lose their tails."
add("en","temporal",E,"Tadpoles lose their tails before they grow legs.",C)
add("en","temporal",E,"Tadpoles grow legs after they lose their tails.",C)
add("en","temporal_converse",E,"Tadpoles lose their tails after they grow legs.",S)
E="A seed germinates when it has water, air and warmth."
add("en","conditional",E,"A seed germinates without water.",C)
add("en","quantifier",E,"A seed always germinates.",I)
add("en","paraphrase",E,"A seed germinates when it has warmth, air and water.",S)
# ---------------- Bangla ----------------
E="চুম্বক লোহাকে আকর্ষণ করে কিন্তু তামাকে আকর্ষণ করে না।"
add("bn","subset",E,"চুম্বক লোহাকে আকর্ষণ করে।",S)
add("bn","negation",E,"চুম্বক তামাকে আকর্ষণ করে।",C)
add("bn","negation",E,"চুম্বক লোহাকে আকর্ষণ করে না।",C)
add("bn","entity_substitution",E,"চুম্বক সোনাকে আকর্ষণ করে না।",I)
E="মানুষের হৃৎপিণ্ডে চারটি প্রকোষ্ঠ আছে।"
add("bn","numeric",E,"মানুষের হৃৎপিণ্ডে তিনটি প্রকোষ্ঠ আছে।",C)
add("bn","number_words",E,"মানুষের হৃৎপিণ্ডে ৪টি প্রকোষ্ঠ আছে।",S)
add("bn","number_words",E,"মানুষের হৃৎপিণ্ডে ৩টি প্রকোষ্ঠ আছে।",C)
E="সমুদ্রপৃষ্ঠে পানি ১০০ ডিগ্রি সেলসিয়াসে ফোটে।"
add("bn","numeric",E,"সমুদ্রপৃষ্ঠে পানি ৯০ ডিগ্রি সেলসিয়াসে ফোটে।",C)
add("bn","digit_script",E,"সমুদ্রপৃষ্ঠে পানি 100 ডিগ্রি সেলসিয়াসে ফোটে।",S)
add("bn","unit",E,"সমুদ্রপৃষ্ঠে পানি ১০০ ডিগ্রি ফারেনহাইটে ফোটে।",C)
E="১৯৭১ সালে মুক্তিযুদ্ধের পর বাংলাদেশ স্বাধীন হয়।"
add("bn","numeric",E,"১৯৫২ সালে বাংলাদেশ স্বাধীন হয়।",C)
add("bn","temporal",E,"মুক্তিযুদ্ধের আগে বাংলাদেশ স্বাধীন হয়।",C)
add("bn","paraphrase",E,"বাংলাদেশ ১৯৭১ সালে স্বাধীন হয়।",S)
E="শব্দ বাতাসের চেয়ে পানিতে দ্রুত চলে।"
add("bn","comparative",E,"শব্দ পানির চেয়ে বাতাসে দ্রুত চলে।",C)
add("bn","comparative",E,"শব্দ বাতাসের চেয়ে পানিতে ধীরে চলে।",C)
add("bn","comparative_converse",E,"শব্দ পানির চেয়ে বাতাসে ধীরে চলে।",S)
E="বন উজাড় মাটির ক্ষয় ঘটায়।"
add("bn","causal_reversal",E,"মাটির ক্ষয় বন উজাড় ঘটায়।",C)
add("bn","added_detail",E,"বন উজাড় বন্যা ঘটায়।",I)
E="সূর্যের আলো না পেলে উদ্ভিদ খাদ্য তৈরি করতে পারে না।"
add("bn","conditional",E,"সূর্যের আলো ছাড়াও উদ্ভিদ খাদ্য তৈরি করতে পারে।",C)
add("bn","synonym",E,"সূর্যের আলো ছাড়া উদ্ভিদ খাদ্য তৈরি করতে পারে না।",S)
E="বেশিরভাগ পোকামাকড়ের ছয়টি পা থাকে।"
add("bn","quantifier",E,"সব পোকামাকড়ের ছয়টি পা থাকে।",I)
add("bn","numeric",E,"বেশিরভাগ পোকামাকড়ের আটটি পা থাকে।",C)
pre=unicodedata.normalize("NFD",E).replace("\u09a1\u09bc","\u09dc")
dec=unicodedata.normalize("NFD",E)
assert pre!=dec and "\u09dc" in pre
add("bn","unicode_form",pre,dec,S)
E="তামা বিদ্যুৎ সুপরিবাহী, কিন্তু রাবার বিদ্যুৎ কুপরিবাহী।"
add("bn","entity_substitution",E,"রাবার বিদ্যুৎ সুপরিবাহী।",C)
add("bn","subset",E,"তামা বিদ্যুৎ সুপরিবাহী।",S)
add("bn","antonym",E,"তামা বিদ্যুৎ কুপরিবাহী।",C)
add("bn","spelling_variant",E,"তামা বিদ্যুত সুপরিবাহী।",S)
E="চাঁদ প্রায় ২৭ দিনে পৃথিবীকে একবার প্রদক্ষিণ করে।"
add("bn","swap",E,"পৃথিবী প্রায় ২৭ দিনে চাঁদকে একবার প্রদক্ষিণ করে।",C)
add("bn","unit",E,"চাঁদ প্রায় ২৭ ঘণ্টায় পৃথিবীকে একবার প্রদক্ষিণ করে।",C)
add("bn","paraphrase",E,"চাঁদ পৃথিবীকে প্রায় ২৭ দিনে একবার প্রদক্ষিণ করে।",S)
E="লবণ পানিতে দ্রবীভূত হয়, কিন্তু বালি হয় না।"
add("bn","negation_ellipsis",E,"বালি পানিতে দ্রবীভূত হয়।",C)
add("bn","subset",E,"লবণ পানিতে দ্রবীভূত হয়।",S)
add("bn","negation",E,"লবণ পানিতে দ্রবীভূত হয় না।",C)
E="খুলি মস্তিষ্ককে রক্ষা করে।"
add("bn","multi_claim",E,"খুলি মস্তিষ্ককে রক্ষা করে এবং পাঁজর হৃৎপিণ্ডকে রক্ষা করে।",I)
# ---------------- Banglish ----------------
E="chumbok loha ke akorshon kore kintu tama ke akorshon kore na."
add("banglish","negation",E,"chumbok tama ke akorshon kore.",C)
add("banglish","subset",E,"chumbok loha ke akorshon kore.",S)
add("banglish","negation",E,"chumbok loha ke akorshon kore na.",C)
E="shobdo batash er cheye panite druto chole."
add("banglish","comparative",E,"shobdo panir cheye batashe druto chole.",C)
add("banglish","added_detail",E,"shobdo shunne druto chole.",I)
E="manusher hritpinde charti prokoshtho ache."
add("banglish","numeric",E,"manusher hritpinde tinti prokoshtho ache.",C)
add("banglish","number_words",E,"manusher hritpinde 4ti prokoshtho ache.",S)
E="1971 sale bangladesh shadhin hoy."
add("banglish","numeric",E,"1952 sale bangladesh shadhin hoy.",C)
add("banglish","paraphrase",E,"bangladesh 1971 sale shadhin hoy.",S)
open("independent_adversarial.jsonl","w").write("".join(json.dumps(r,ensure_ascii=False)+"\n" for r in rows))
import collections
print(len(rows), collections.Counter(r["label"] for r in rows), collections.Counter(r["lang"] for r in rows))