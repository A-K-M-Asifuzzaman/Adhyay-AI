"""QA-01-R4 final evaluation set (self-authored). Written and hashed before any R4 verifier
design work; not to be inspected or evaluated until the frozen final run."""
import json, collections
S,C,I="supported","contradicted","insufficient"
rows=[]
def add(lang,cat,ev,claim,label):
    rows.append({"id":f"f{len(rows)+1:03d}","lang":lang,"category":cat,"evidence":ev if isinstance(ev,list) else [ev],"claim":claim,"label":label})
# ======================= English (80) =======================
E="A rainbow has seven colours, and red always appears on the outer edge of the arc."
add("en","subset",E,"Red appears on the outer edge of a rainbow's arc.",S)
add("en","number_words",E,"A rainbow has 7 colours.",S)
add("en","numeric",E,"A rainbow has nine colours.",C)
add("en","swap",E,"Violet appears on the outer edge of the arc, and red on the inner edge.",C)
add("en","added_detail",E,"Rainbows appear only after rain.",I)
E="The kidneys filter waste from the blood and produce urine; an adult has two kidneys."
add("en","paraphrase",E,"Waste is filtered out of the blood by the kidneys.",S)
add("en","numeric",E,"An adult has three kidneys.",C)
add("en","swap",E,"The blood filters waste from the kidneys.",C)
add("en","multi_claim",E,"The kidneys filter waste from the blood and also store sugar.",I)
E="Honeybees collect nectar from flowers and turn it into honey inside the hive."
add("en","paraphrase",E,"Inside the hive, honeybees make honey from flower nectar.",S)
add("en","entity_substitution",E,"Honeybees collect pollen from rocks.",C)
add("en","causal_reversal",E,"Honey is turned into nectar by honeybees.",C)
add("en","added_detail",E,"A honeybee can fly 10 kilometres in a day.",I)
E="The Bangabandhu Bridge over the Jamuna River is about 4.8 kilometres long and opened in 1998."
add("en","unit_conversion",E,"The Bangabandhu Bridge is about 4,800 metres long.",S)
add("en","decimal",E,"The Bangabandhu Bridge is about 48 kilometres long.",C)
add("en","numeric",E,"The Bangabandhu Bridge opened in 1989.",C)
add("en","clause_numbers",E,"The Bangabandhu Bridge is about 1998 metres long.",C)
add("en","unit_abbreviation",E,"The bridge over the Jamuna is about 4.8 km long.",S)
E="Water has a density of about 1 gram per cubic centimetre, while iron has a density of about 7.9 grams per cubic centimetre."
add("en","compound_unit",E,"Iron has a density of about 7.9 g/cm³.",S)
add("en","clause_numbers",E,"Water has a density of about 7.9 grams per cubic centimetre.",C)
add("en","comparative",E,"Water is denser than iron.",C)
add("en","comparative_converse",E,"Iron is denser than water.",S)
E="Light from the Sun travels at about 3 × 10^8 metres per second and takes about 8 minutes to reach the Earth."
add("en","scientific_notation",E,"Sunlight travels at about 300,000,000 metres per second.",S)
add("en","scientific_notation",E,"Sunlight travels at about 3 × 10^6 metres per second.",C)
add("en","unit",E,"Sunlight takes about 8 hours to reach the Earth.",C)
add("en","paraphrase",E,"It takes sunlight roughly eight minutes to arrive at the Earth.",S)
E="On Earth, a falling object speeds up at about 9.8 metres per second squared if air resistance is ignored."
add("en","compound_unit",E,"Ignoring air resistance, a falling object on Earth accelerates at about 9.8 m/s².",S)
add("en","numeric",E,"A falling object on Earth speeds up at about 98 metres per second squared.",C)
add("en","conditional",E,"Air resistance is always ignored on Earth.",I)
E="Mercury is the planet closest to the Sun, but Venus is the hottest planet."
add("en","subset",E,"Venus is the hottest planet.",S)
add("en","clause_association",E,"Mercury is the hottest planet.",C)
add("en","clause_association",E,"Venus is the planet closest to the Sun.",C)
add("en","negation",E,"Mercury is not the planet closest to the Sun.",C)
E="Jupiter is the largest planet in the solar system, and Mars has two small moons."
add("en","number_words",E,"Mars has 2 small moons.",S)
add("en","clause_association",E,"Jupiter has two small moons.",I)
add("en","superlative",E,"Mars is the largest planet in the solar system.",C)
E="The Earth turns once on its axis in about 24 hours and goes around the Sun in about 365 days."
add("en","paraphrase",E,"The Earth completes one rotation on its axis in roughly a day of 24 hours.",S)
add("en","clause_numbers",E,"The Earth goes around the Sun in about 24 hours.",C)
add("en","unit",E,"The Earth turns once on its axis in about 24 days.",C)
add("en","multi_claim",E,"The Earth rotates in about 24 hours and revolves around the Sun in about 365 days.",S)
E="The angles of a triangle always add up to 180 degrees."
add("en","numeric",E,"The angles of a triangle always add up to 360 degrees.",C)
add("en","paraphrase",E,"The sum of a triangle's angles is always 180°.",S)
add("en","entity_substitution",E,"The angles of a square always add up to 180 degrees.",C)
E="Speed is distance divided by time, so a cyclist who rides 30 kilometres in 2 hours has an average speed of 15 kilometres per hour."
add("en","compound_unit",E,"The cyclist's average speed is 15 km/h.",S)
add("en","numeric",E,"The cyclist's average speed is 60 kilometres per hour.",C)
add("en","paraphrase",E,"Speed equals distance divided by time.",S)
add("en","causal_reversal",E,"Time is distance divided by speed, so the cyclist rides for 15 hours.",C)
E="Friction slows moving objects and produces heat; rough surfaces cause more friction than smooth ones."
add("en","comparative",E,"Smooth surfaces cause more friction than rough ones.",C)
add("en","comparative_converse",E,"Smooth surfaces cause less friction than rough surfaces.",S)
add("en","causal",E,"Friction produces heat.",S)
add("en","quantifier",E,"Friction always stops moving objects completely.",I)
E="Mitochondria release energy from food, so they are often called the powerhouse of the cell."
add("en","synonym",E,"Mitochondria free energy stored in food.",S)
add("en","entity_substitution",E,"The nucleus is often called the powerhouse of the cell.",C)
add("en","added_detail",E,"Mitochondria contain their own DNA.",I)
E="A battery changes chemical energy into electrical energy."
add("en","swap",E,"A battery changes electrical energy into chemical energy.",C)
add("en","paraphrase",E,"In a battery, chemical energy is converted to electrical energy.",S)
add("en","added_detail",E,"A battery can be recharged hundreds of times.",I)
E="Victory Day is celebrated in Bangladesh on 16 December, and Independence Day on 26 March."
add("en","clause_numbers",E,"Victory Day is celebrated on 26 March.",C)
add("en","date_format",E,"Independence Day is celebrated on March 26.",S)
add("en","date",E,"Victory Day is celebrated on 21 February.",C)
E="Kazi Nazrul Islam is the national poet of Bangladesh."
add("en","entity_substitution",E,"Rabindranath Tagore is the national poet of Bangladesh.",C)
add("en","paraphrase",E,"The national poet of Bangladesh is Kazi Nazrul Islam.",S)
add("en","added_detail",E,"Kazi Nazrul Islam wrote more than 3,000 songs.",I)
E="Hilsa is the national fish of Bangladesh. The water lily, or shapla, is the national flower."
add("en","multi_quote",["Hilsa is the national fish of Bangladesh.","The water lily, or shapla, is the national flower."],"The national fish is hilsa and the national flower is the shapla.",S)
add("en","clause_association",["Hilsa is the national fish of Bangladesh.","The water lily, or shapla, is the national flower."],"The shapla is the national fish of Bangladesh.",C)
add("en","added_detail",["Hilsa is the national fish of Bangladesh.","The water lily, or shapla, is the national flower."],"The jackfruit is the national fruit of Bangladesh.",I)
E="Most adults have 32 permanent teeth, while children usually have 20 milk teeth."
add("en","quantifier",E,"All adults have 32 permanent teeth.",I)
add("en","clause_numbers",E,"Children usually have 32 milk teeth.",C)
add("en","number_words",E,"Children usually have twenty milk teeth.",S)
E="Plastic takes hundreds of years to break down, but paper usually breaks down within a few months."
add("en","clause_association",E,"Plastic usually breaks down within a few months.",C)
add("en","subset",E,"Paper usually breaks down within a few months.",S)
add("en","negation",E,"Paper does not break down within a few months.",C)
E="A compass needle points north because it lines up with the Earth's magnetic field."
add("en","causal",E,"A compass needle points north because it aligns with the Earth's magnetic field.",S)
add("en","causal_reversal",E,"The Earth's magnetic field lines up with the compass needle.",C)
add("en","entity_substitution",E,"A compass needle points east.",C)
# ======================= Bangla (70) =======================
E="রংধনুতে সাতটি রং থাকে, আর লাল রং সবসময় ধনুকের বাইরের দিকে থাকে।"
add("bn","number_words",E,"রংধনুতে ৭টি রং থাকে।",S)
add("bn","numeric",E,"রংধনুতে নয়টি রং থাকে।",C)
add("bn","subset",E,"লাল রং ধনুকের বাইরের দিকে থাকে।",S)
add("bn","added_detail",E,"শুধু বৃষ্টির পরেই রংধনু দেখা যায়।",I)
E="বৃক্ক রক্ত থেকে বর্জ্য পদার্থ ছেঁকে নেয় এবং মূত্র তৈরি করে।"
add("bn","paraphrase",E,"রক্তের বর্জ্য পদার্থ বৃক্ক ছেঁকে নেয়।",S)
add("bn","swap",E,"রক্ত বৃক্ক থেকে বর্জ্য পদার্থ ছেঁকে নেয়।",C)
add("bn","multi_claim",E,"বৃক্ক বর্জ্য ছেঁকে নেয় এবং চিনি জমা রাখে।",I)
E="মৌমাছি ফুল থেকে মধুরস সংগ্রহ করে মৌচাকে মধু তৈরি করে।"
add("bn","paraphrase",E,"মৌচাকে মৌমাছি ফুলের মধুরস দিয়ে মধু তৈরি করে।",S)
add("bn","entity_substitution",E,"মৌমাছি পাথর থেকে মধুরস সংগ্রহ করে।",C)
add("bn","added_detail",E,"একটি মৌমাছি দিনে ১০ কিলোমিটার উড়তে পারে।",I)
E="যমুনা নদীর উপর বঙ্গবন্ধু সেতু প্রায় ৪.৮ কিলোমিটার লম্বা এবং ১৯৯৮ সালে চালু হয়।"
add("bn","decimal",E,"বঙ্গবন্ধু সেতু প্রায় ৪৮ কিলোমিটার লম্বা।",C)
add("bn","numeric",E,"বঙ্গবন্ধু সেতু ১৯৮৯ সালে চালু হয়।",C)
add("bn","digit_script",E,"বঙ্গবন্ধু সেতু প্রায় 4.8 কিলোমিটার লম্বা।",S)
add("bn","unit_conversion",E,"বঙ্গবন্ধু সেতু প্রায় ৪৮০০ মিটার লম্বা।",S)
add("bn","clause_numbers",E,"বঙ্গবন্ধু সেতু ১৯৯৮ মিটার লম্বা।",C)
E="পানির ঘনত্ব প্রতি ঘন সেন্টিমিটারে প্রায় ১ গ্রাম, কিন্তু লোহার ঘনত্ব প্রায় ৭.৯ গ্রাম।"
add("bn","clause_numbers",E,"পানির ঘনত্ব প্রতি ঘন সেন্টিমিটারে প্রায় ৭.৯ গ্রাম।",C)
add("bn","subset",E,"লোহার ঘনত্ব প্রতি ঘন সেন্টিমিটারে প্রায় ৭.৯ গ্রাম।",S)
add("bn","comparative",E,"পানির ঘনত্ব লোহার চেয়ে বেশি।",C)
E="সূর্যের আলো পৃথিবীতে পৌঁছাতে প্রায় ৮ মিনিট সময় নেয়।"
add("bn","unit",E,"সূর্যের আলো পৃথিবীতে পৌঁছাতে প্রায় ৮ ঘণ্টা সময় নেয়।",C)
add("bn","number_words",E,"সূর্যের আলো পৃথিবীতে পৌঁছাতে প্রায় আট মিনিট লাগে।",S)
add("bn","numeric",E,"সূর্যের আলো পৃথিবীতে পৌঁছাতে প্রায় ১৮ মিনিট সময় নেয়।",C)
E="বুধ সূর্যের সবচেয়ে কাছের গ্রহ, কিন্তু শুক্র সবচেয়ে উষ্ণ গ্রহ।"
add("bn","subset",E,"শুক্র সবচেয়ে উষ্ণ গ্রহ।",S)
add("bn","clause_association",E,"বুধ সবচেয়ে উষ্ণ গ্রহ।",C)
add("bn","negation",E,"বুধ সূর্যের সবচেয়ে কাছের গ্রহ নয়।",C)
E="বৃহস্পতি সৌরজগতের সবচেয়ে বড় গ্রহ, আর মঙ্গলের দুটি ছোট উপগ্রহ আছে।"
add("bn","number_words",E,"মঙ্গলের ২টি ছোট উপগ্রহ আছে।",S)
add("bn","superlative",E,"মঙ্গল সৌরজগতের সবচেয়ে বড় গ্রহ।",C)
add("bn","clause_association",E,"বৃহস্পতির দুটি ছোট উপগ্রহ আছে।",I)
E="পৃথিবী প্রায় ২৪ ঘণ্টায় নিজ অক্ষে একবার ঘোরে এবং প্রায় ৩৬৫ দিনে সূর্যকে প্রদক্ষিণ করে।"
add("bn","clause_numbers",E,"পৃথিবী প্রায় ২৪ ঘণ্টায় সূর্যকে প্রদক্ষিণ করে।",C)
add("bn","paraphrase",E,"নিজ অক্ষে একবার ঘুরতে পৃথিবীর প্রায় ২৪ ঘণ্টা লাগে।",S)
add("bn","unit",E,"পৃথিবী প্রায় ২৪ দিনে নিজ অক্ষে একবার ঘোরে।",C)
E="ত্রিভুজের তিন কোণের সমষ্টি সবসময় ১৮০ ডিগ্রি।"
add("bn","numeric",E,"ত্রিভুজের তিন কোণের সমষ্টি সবসময় ৩৬০ ডিগ্রি।",C)
add("bn","digit_script",E,"ত্রিভুজের তিন কোণের সমষ্টি সবসময় 180 ডিগ্রি।",S)
add("bn","entity_substitution",E,"বর্গের চার কোণের সমষ্টি সবসময় ১৮০ ডিগ্রি।",C)
E="গতিবেগ হলো দূরত্বকে সময় দিয়ে ভাগ করা; ২ ঘণ্টায় ৩০ কিলোমিটার গেলে গড় গতিবেগ ঘণ্টায় ১৫ কিলোমিটার।"
add("bn","numeric",E,"২ ঘণ্টায় ৩০ কিলোমিটার গেলে গড় গতিবেগ ঘণ্টায় ৬০ কিলোমিটার।",C)
add("bn","subset",E,"২ ঘণ্টায় ৩০ কিলোমিটার গেলে গড় গতিবেগ ঘণ্টায় ১৫ কিলোমিটার।",S)
add("bn","compound_unit",E,"২ ঘণ্টায় ৩০ কিলোমিটার গেলে গড় গতিবেগ ১৫ কিমি/ঘণ্টা।",S)
E="ঘর্ষণ চলমান বস্তুকে ধীর করে এবং তাপ উৎপন্ন করে; মসৃণ তলের চেয়ে অমসৃণ তলে ঘর্ষণ বেশি হয়।"
add("bn","comparative",E,"অমসৃণ তলের চেয়ে মসৃণ তলে ঘর্ষণ বেশি হয়।",C)
add("bn","comparative_converse",E,"অমসৃণ তলের চেয়ে মসৃণ তলে ঘর্ষণ কম হয়।",S)
add("bn","causal",E,"ঘর্ষণ তাপ উৎপন্ন করে।",S)
add("bn","quantifier",E,"ঘর্ষণ সবসময় চলমান বস্তুকে পুরোপুরি থামিয়ে দেয়।",I)
E="মাইটোকন্ড্রিয়া খাদ্য থেকে শক্তি মুক্ত করে, তাই একে কোষের শক্তিঘর বলা হয়।"
add("bn","entity_substitution",E,"নিউক্লিয়াসকে কোষের শক্তিঘর বলা হয়।",C)
add("bn","subset",E,"মাইটোকন্ড্রিয়াকে কোষের শক্তিঘর বলা হয়।",S)
add("bn","added_detail",E,"মাইটোকন্ড্রিয়ার নিজস্ব ডিএনএ আছে।",I)
E="ব্যাটারি রাসায়নিক শক্তিকে বৈদ্যুতিক শক্তিতে রূপান্তর করে।"
add("bn","swap",E,"ব্যাটারি বৈদ্যুতিক শক্তিকে রাসায়নিক শক্তিতে রূপান্তর করে।",C)
add("bn","paraphrase",E,"ব্যাটারিতে রাসায়নিক শক্তি বৈদ্যুতিক শক্তিতে পরিণত হয়।",S)
add("bn","added_detail",E,"ব্যাটারি শত শত বার রিচার্জ করা যায়।",I)
E="বাংলাদেশে ১৬ ডিসেম্বর বিজয় দিবস এবং ২৬ মার্চ স্বাধীনতা দিবস পালিত হয়।"
add("bn","clause_numbers",E,"বাংলাদেশে ২৬ মার্চ বিজয় দিবস পালিত হয়।",C)
add("bn","subset",E,"বাংলাদেশে ২৬ মার্চ স্বাধীনতা দিবস পালিত হয়।",S)
add("bn","date",E,"বাংলাদেশে ২১ ফেব্রুয়ারি বিজয় দিবস পালিত হয়।",C)
E="কাজী নজরুল ইসলাম বাংলাদেশের জাতীয় কবি।"
add("bn","entity_substitution",E,"রবীন্দ্রনাথ ঠাকুর বাংলাদেশের জাতীয় কবি।",C)
add("bn","paraphrase",E,"বাংলাদেশের জাতীয় কবি কাজী নজরুল ইসলাম।",S)
add("bn","negation",E,"কাজী নজরুল ইসলাম বাংলাদেশের জাতীয় কবি নন।",C)
E="ইলিশ বাংলাদেশের জাতীয় মাছ, আর শাপলা জাতীয় ফুল।"
add("bn","clause_association",E,"শাপলা বাংলাদেশের জাতীয় মাছ।",C)
add("bn","subset",E,"শাপলা বাংলাদেশের জাতীয় ফুল।",S)
add("bn","added_detail",E,"কাঁঠাল বাংলাদেশের জাতীয় ফল।",I)
E="বেশিরভাগ প্রাপ্তবয়স্কের ৩২টি স্থায়ী দাঁত থাকে, কিন্তু শিশুদের সাধারণত ২০টি দুধদাঁত থাকে।"
add("bn","quantifier",E,"সব প্রাপ্তবয়স্কের ৩২টি স্থায়ী দাঁত থাকে।",I)
add("bn","clause_numbers",E,"শিশুদের সাধারণত ৩২টি দুধদাঁত থাকে।",C)
add("bn","number_words",E,"শিশুদের সাধারণত বিশটি দুধদাঁত থাকে।",S)
E="প্লাস্টিক পচতে শত শত বছর লাগে, কিন্তু কাগজ সাধারণত কয়েক মাসের মধ্যে পচে যায়।"
add("bn","clause_association",E,"প্লাস্টিক সাধারণত কয়েক মাসের মধ্যে পচে যায়।",C)
add("bn","subset",E,"কাগজ সাধারণত কয়েক মাসের মধ্যে পচে যায়।",S)
add("bn","negation",E,"কাগজ কয়েক মাসের মধ্যে পচে না।",C)
E="কম্পাসের কাঁটা উত্তর দিকে নির্দেশ করে কারণ এটি পৃথিবীর চৌম্বক ক্ষেত্রের সাথে সারিবদ্ধ হয়।"
add("bn","entity_substitution",E,"কম্পাসের কাঁটা পূর্ব দিকে নির্দেশ করে।",C)
add("bn","causal",E,"পৃথিবীর চৌম্বক ক্ষেত্রের কারণে কম্পাসের কাঁটা উত্তর দিকে থাকে।",S)
add("bn","code_switching",E,"কম্পাসের needle উত্তর দিকে point করে।",S)
E="বৃক্ষ কার্বন ডাইঅক্সাইড শোষণ করে, আর প্রাণী শ্বাসের সাথে কার্বন ডাইঅক্সাইড ত্যাগ করে।"
add("bn","clause_association",E,"প্রাণী কার্বন ডাইঅক্সাইড শোষণ করে।",C)
add("bn","code_switching",E,"বৃক্ষ carbon dioxide শোষণ করে।",S)
add("bn","added_detail",E,"একটি বড় গাছ বছরে ২০ কেজি কার্বন ডাইঅক্সাইড শোষণ করে।",I)
E="শব্দ বাতাসে প্রতি সেকেন্ডে প্রায় ৩৪৩ মিটার বেগে চলে।"
add("bn","compound_unit",E,"শব্দ বাতাসে প্রায় ৩৪৩ মিটার/সেকেন্ড বেগে চলে।",S)
add("bn","numeric",E,"শব্দ বাতাসে প্রতি সেকেন্ডে প্রায় ৪৩৩ মিটার বেগে চলে।",C)
add("bn","unit",E,"শব্দ বাতাসে প্রতি সেকেন্ডে প্রায় ৩৪৩ কিলোমিটার বেগে চলে।",C)
add("bn","code_switching",E,"শব্দ বাতাসে প্রায় 343 m/s বেগে চলে।",S)
# ======================= Banglish (30) =======================
E="rongdhonute shatti rong thake, ar lal rong shobshomoy baire thake."
add("banglish","number_words",E,"rongdhonute 7ti rong thake.",S)
add("banglish","numeric",E,"rongdhonute noyti rong thake.",C)
add("banglish","subset",E,"lal rong baire thake.",S)
E="bangabandhu setu prai 4.8 kilometer lomba ebong 1998 sale chalu hoy."
add("banglish","decimal",E,"bangabandhu setu prai 48 kilometer lomba.",C)
add("banglish","clause_numbers",E,"bangabandhu setu 1998 meter lomba.",C)
add("banglish","subset",E,"bangabandhu setu 1998 sale chalu hoy.",S)
E="budh shurjer shobcheye kacher groho, kintu shukro shobcheye ushno groho."
add("banglish","clause_association",E,"budh shobcheye ushno groho.",C)
add("banglish","subset",E,"shukro shobcheye ushno groho.",S)
add("banglish","negation",E,"budh shurjer shobcheye kacher groho noy.",C)
E="battery rasayonik shoktike boidyutik shoktite ruupantor kore."
add("banglish","swap",E,"battery boidyutik shoktike rasayonik shoktite ruupantor kore.",C)
add("banglish","subset",E,"battery rasayonik shoktike boidyutik shoktite ruupantor kore.",S)
add("banglish","added_detail",E,"battery shoto bar recharge kora jay.",I)
E="16 december bijoy dibosh ebong 26 march shadhinota dibosh palito hoy."
add("banglish","clause_numbers",E,"26 march bijoy dibosh palito hoy.",C)
add("banglish","subset",E,"16 december bijoy dibosh palito hoy.",S)
add("banglish","date",E,"21 february bijoy dibosh palito hoy.",C)
E="kazi nazrul islam bangladesher jatiyo kobi."
add("banglish","entity_substitution",E,"rabindranath thakur bangladesher jatiyo kobi.",C)
add("banglish","paraphrase",E,"bangladesher jatiyo kobi kazi nazrul islam.",S)
E="beshirbhag prapto boyoskoder 32ti sthayi dat thake, kintu shishuder shadharonoto 20ti dudh dat thake."
add("banglish","quantifier",E,"shob prapto boyoskoder 32ti sthayi dat thake.",I)
add("banglish","clause_numbers",E,"shishuder shadharonoto 32ti dudh dat thake.",C)
add("banglish","subset",E,"shishuder shadharonoto 20ti dudh dat thake.",S)
E="ghorshon cholonto bostuke dhir kore ebong tap utpanno kore."
add("banglish","negation",E,"ghorshon tap utpanno kore na.",C)
add("banglish","subset",E,"ghorshon tap utpanno kore.",S)
add("banglish","added_detail",E,"ghorshon shob shomoy bostuke thamiye dey.",I)
E="shobdo batashe prati second e prai 343 meter bege chole."
add("banglish","numeric",E,"shobdo batashe prati second e prai 433 meter bege chole.",C)
add("banglish","compound_unit",E,"shobdo batashe prai 343 m/s bege chole.",S)
add("banglish","unit",E,"shobdo batashe prati second e prai 343 kilometer bege chole.",C)
E="ilish bangladesher jatiyo mach, ar shapla jatiyo phul."
add("banglish","clause_association",E,"shapla bangladesher jatiyo mach.",C)
add("banglish","subset",E,"shapla jatiyo phul.",S)
add("banglish","added_detail",E,"kathal bangladesher jatiyo phol.",I)
open("r4_final_eval.jsonl","w").write("".join(json.dumps(r,ensure_ascii=False)+"\n" for r in rows))
c=collections.Counter((r["lang"],r["label"]) for r in rows)
print(len(rows)); [print(k, c[k]) for k in sorted(c)]
