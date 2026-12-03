"""QA-01-R3 final unseen claim-support set. Written and hashed before any R3 validator change."""
import json, collections
S,C,I="supported","contradicted","insufficient"
rows=[]
def add(lang,cat,ev,claim,label):
    rows.append({"id":f"u{len(rows)+1:03d}","lang":lang,"category":cat,"evidence":ev if isinstance(ev,list) else [ev],"claim":claim,"label":label})
# ---------- English ----------
E="An adult human skeleton has 206 bones."
add("en","paraphrase",E,"There are 206 bones in the skeleton of an adult human.",S)
add("en","numeric",E,"An adult human skeleton has 260 bones.",C)
add("en","added_detail",E,"A newborn baby has about 300 bones.",I)
add("en","number_format",E,"The adult human skeleton contains two hundred and six bones.",S)
E="Light travels at about 300,000 kilometres per second, which is much faster than sound."
add("en","numeric",E,"Light travels at about 3,000 kilometres per second.",C)
add("en","unit",E,"Light travels at about 300,000 metres per second.",C)
add("en","comparative",E,"Sound is much faster than light.",C)
add("en","comparative_converse",E,"Sound is much slower than light.",S)
add("en","subset",E,"Light moves at roughly 300,000 kilometres every second.",S)
E="Dhaka is the capital of Bangladesh, and Chattogram is its main seaport."
add("en","subset",E,"Chattogram is the main seaport of Bangladesh.",S)
add("en","swap",E,"Chattogram is the capital of Bangladesh, and Dhaka is its main seaport.",C)
add("en","entity_substitution",E,"Khulna is the capital of Bangladesh.",C)
add("en","added_detail",E,"Dhaka is the largest city in South Asia.",I)
E="The Language Movement took place in 1952, and Bangladesh won independence in 1971."
add("en","temporal",E,"Bangladesh won independence before the Language Movement.",C)
add("en","temporal_converse",E,"The Language Movement happened before Bangladesh won independence.",S)
add("en","numeric",E,"The Language Movement took place in 1971.",C)
add("en","subset",E,"The Language Movement took place in 1952.",S)
E="A lever is a simple machine that helps us lift heavy loads with less effort."
add("en","antonym",E,"A lever makes lifting heavy loads take more effort.",C)
add("en","paraphrase",E,"With a lever, heavy loads can be lifted using less effort.",S)
add("en","added_detail",E,"A lever is the oldest simple machine.",I)
add("en","quantifier",E,"Every simple machine is a lever.",I)
E="Green plants are producers; deer are herbivores, and tigers are carnivores that eat deer."
add("en","swap",E,"Deer eat tigers.",C)
add("en","subset",E,"Tigers eat deer.",S)
add("en","entity_substitution",E,"Deer are carnivores.",C)
add("en","synonym",E,"Deer are plant-eaters.",S)
add("en","multi_claim",E,"Tigers eat deer, and they also eat fish.",I)
E="When an electric circuit is broken, current stops flowing and the bulb goes out."
add("en","conditional",E,"Current keeps flowing when the circuit is broken.",C)
add("en","paraphrase",E,"If the circuit is broken, the bulb stops glowing because no current flows.",S)
add("en","conditional",E,"The circuit is broken.",I)
add("en","causal_reversal",E,"The bulb going out breaks the circuit.",C)
E="Mount Everest is 8,849 metres high, making it the highest mountain on Earth."
add("en","numeric",E,"Mount Everest is 8,489 metres high.",C)
add("en","unit",E,"Mount Everest is 8,849 feet high.",C)
add("en","paraphrase",E,"The highest mountain on Earth, Mount Everest, rises 8,849 metres.",S)
add("en","number_format",E,"Mount Everest is 8849 m high.",S)
add("en","superlative",E,"Mount Everest is the second highest mountain on Earth.",C)
E="Cox's Bazar has a sandy beach about 120 kilometres long."
add("en","numeric",E,"Cox's Bazar has a sandy beach about 12 kilometres long.",C)
add("en","paraphrase",E,"The beach at Cox's Bazar stretches for roughly 120 km.",S)
add("en","added_detail",E,"Cox's Bazar has the longest natural sea beach in the world.",I)
E="Vaccines train the immune system to recognise germs; they do not cure an infection that has already started."
add("en","negation",E,"Vaccines cure an infection that has already started.",C)
add("en","subset",E,"Vaccines train the immune system to recognise germs.",S)
add("en","negation",E,"Vaccines do not train the immune system.",C)
add("en","negation",E,"A vaccine does not cure an infection that has already begun.",S)
E="Arteries carry blood away from the heart, while veins carry blood back to the heart."
add("en","swap",E,"Veins carry blood away from the heart.",C)
add("en","subset",E,"Veins carry blood back to the heart.",S)
add("en","swap",E,"Arteries carry blood back to the heart, while veins carry it away.",C)
add("en","paraphrase",E,"Blood returns to the heart through the veins.",S)
E="A rectangle 5 cm long and 3 cm wide has an area of 15 square centimetres."
add("en","numeric",E,"A rectangle 5 cm long and 3 cm wide has an area of 8 square centimetres.",C)
add("en","unit",E,"A rectangle 5 cm long and 3 cm wide has an area of 15 square metres.",C)
add("en","paraphrase",E,"The area of a 5 cm by 3 cm rectangle is 15 cm².",S)
E="Bangladesh has six seasons. The monsoon brings heavy rain from June to August."
add("en","subset",E,"The monsoon brings heavy rain.",S)
add("en","numeric",E,"Bangladesh has four seasons.",C)
add("en","temporal",E,"The monsoon brings heavy rain from December to February.",C)
add("en","added_detail",E,"The monsoon causes floods every year.",I)
add("en","multi_quote",["Bangladesh has six seasons.","The monsoon brings heavy rain from June to August."],"Bangladesh has six seasons, and heavy monsoon rain falls from June to August.",S)
E="Seven is a prime number because its only factors are 1 and itself, but nine is not prime."
add("en","negation",E,"Nine is a prime number.",C)
add("en","subset",E,"Seven is a prime number.",S)
add("en","double_negation",E,"It is not true that nine is a prime number.",S)
add("en","negation",E,"Seven is not a prime number.",C)
E="Tea is grown mainly in the hilly Sylhet region."
add("en","entity_substitution",E,"Tea is grown mainly in the flat Barishal region.",C)
add("en","paraphrase",E,"Most tea is grown in the Sylhet hills.",S)
add("en","added_detail",E,"Sylhet tea is exported to Europe.",I)
# ---------- Bangla ----------
E="প্রাপ্তবয়স্ক মানুষের কঙ্কালে ২০৬টি হাড় থাকে।"
add("bn","subset",E,"প্রাপ্তবয়স্ক মানুষের কঙ্কালে ২০৬টি হাড় আছে।",S)
add("bn","numeric",E,"প্রাপ্তবয়স্ক মানুষের কঙ্কালে ২৬০টি হাড় থাকে।",C)
add("bn","digit_script",E,"প্রাপ্তবয়স্ক মানুষের কঙ্কালে 206টি হাড় থাকে।",S)
E="ঢাকা বাংলাদেশের রাজধানী, আর চট্টগ্রাম প্রধান সমুদ্রবন্দর।"
add("bn","swap",E,"চট্টগ্রাম বাংলাদেশের রাজধানী।",C)
add("bn","subset",E,"চট্টগ্রাম প্রধান সমুদ্রবন্দর।",S)
add("bn","added_detail",E,"ঢাকা পৃথিবীর সবচেয়ে বড় শহর।",I)
E="ভাষা আন্দোলন হয়েছিল ১৯৫২ সালে।"
add("bn","numeric",E,"ভাষা আন্দোলন হয়েছিল ১৯৭১ সালে।",C)
add("bn","paraphrase",E,"১৯৫২ সালে ভাষা আন্দোলন হয়।",S)
E="আলো শব্দের চেয়ে অনেক দ্রুত চলে।"
add("bn","comparative",E,"শব্দ আলোর চেয়ে অনেক দ্রুত চলে।",C)
add("bn","comparative_converse",E,"শব্দ আলোর চেয়ে অনেক ধীরে চলে।",S)
add("bn","antonym",E,"আলো শব্দের চেয়ে অনেক ধীরে চলে।",C)
E="ধমনী হৃৎপিণ্ড থেকে রক্ত বহন করে, কিন্তু শিরা হৃৎপিণ্ডে রক্ত ফিরিয়ে আনে।"
add("bn","subset",E,"শিরা হৃৎপিণ্ডে রক্ত ফিরিয়ে আনে।",S)
add("bn","swap",E,"শিরা হৃৎপিণ্ড থেকে রক্ত বহন করে।",C)
add("bn","negation",E,"শিরা হৃৎপিণ্ডে রক্ত ফিরিয়ে আনে না।",C)
E="বৈদ্যুতিক বর্তনী ভেঙে গেলে বিদ্যুৎ প্রবাহ বন্ধ হয়ে যায়।"
add("bn","conditional",E,"বর্তনী ভেঙে গেলেও বিদ্যুৎ প্রবাহ চলতে থাকে।",C)
add("bn","paraphrase",E,"বর্তনী ভাঙলে বিদ্যুৎ প্রবাহ থেমে যায়।",S)
add("bn","conditional",E,"বৈদ্যুতিক বর্তনী ভেঙে গেছে।",I)
E="বাংলাদেশে ছয়টি ঋতু আছে।"
add("bn","number_words",E,"বাংলাদেশে ৬টি ঋতু আছে।",S)
add("bn","numeric",E,"বাংলাদেশে চারটি ঋতু আছে।",C)
add("bn","quantifier",E,"পৃথিবীর সব দেশে ছয়টি ঋতু আছে।",I)
E="সাত একটি মৌলিক সংখ্যা, কিন্তু নয় মৌলিক সংখ্যা নয়।"
add("bn","negation",E,"নয় একটি মৌলিক সংখ্যা।",C)
add("bn","subset",E,"সাত একটি মৌলিক সংখ্যা।",S)
add("bn","negation",E,"সাত মৌলিক সংখ্যা নয়।",C)
E="চা প্রধানত সিলেটের পাহাড়ি অঞ্চলে চাষ হয়।"
add("bn","entity_substitution",E,"চা প্রধানত বরিশালের সমতল অঞ্চলে চাষ হয়।",C)
add("bn","paraphrase",E,"সিলেটের পাহাড়ি অঞ্চলে প্রধানত চা চাষ হয়।",S)
add("bn","added_detail",E,"সিলেটের চা ইউরোপে রপ্তানি হয়।",I)
E="বাঘ হরিণ খায়, আর হরিণ ঘাস খায়।"
add("bn","swap",E,"হরিণ বাঘ খায়।",C)
add("bn","subset",E,"হরিণ ঘাস খায়।",S)
add("bn","multi_claim",E,"বাঘ হরিণ খায় এবং মাছও খায়।",I)
E="টিকা রোগ প্রতিরোধ ব্যবস্থাকে জীবাণু চিনতে শেখায়।"
add("bn","negation",E,"টিকা রোগ প্রতিরোধ ব্যবস্থাকে জীবাণু চিনতে শেখায় না।",C)
add("bn","added_detail",E,"টিকা সব রোগ সারিয়ে তোলে।",I)
add("bn","subset",E,"টিকা জীবাণু চিনতে শেখায়।",S)
# ---------- Banglish ----------
E="dhaka bangladesher rajdhani, ar chattogram prodhan shomudro bondor."
add("banglish","subset",E,"chattogram prodhan shomudro bondor.",S)
add("banglish","swap",E,"chattogram bangladesher rajdhani.",C)
E="alo shobder cheye onek druto chole."
add("banglish","comparative",E,"shobdo alor cheye onek druto chole.",C)
add("banglish","subset",E,"alo onek druto chole.",S)
E="bangladeshe chhoyti ritu ache."
add("banglish","numeric",E,"bangladeshe charti ritu ache.",C)
add("banglish","paraphrase",E,"bangladeshe chhoyti ritu ache.",S)
E="shat ekti moulik shongkha, kintu noy moulik shongkha noy."
add("banglish","negation",E,"noy ekti moulik shongkha.",C)
add("banglish","subset",E,"shat ekti moulik shongkha.",S)
E="tika jibanu chinte shekhay."
add("banglish","added_detail",E,"tika shob rog sharay.",I)
open("final_unseen.jsonl","w").write("".join(json.dumps(r,ensure_ascii=False)+"\n" for r in rows))
print(len(rows), dict(collections.Counter(r["label"] for r in rows)), dict(collections.Counter(r["lang"] for r in rows)))
