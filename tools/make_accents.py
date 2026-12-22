"""Writes Shadow/accents.json, the accent list used by the app and by shadowclip.py. Run after a change: python3 tools/make_accents.py"""
import json
from pathlib import Path

def sub(code):  # flag of a UK nation, for example gbeng
    return "\U0001F3F4" + "".join(chr(0xE0000 + ord(c)) for c in code) + "\U000E007F"

ENG, SCO, WAL = sub("gbeng"), sub("gbsct"), sub("gbwls")
# id | name | region | country | flag | about | listen for (separated by ;)
ROWS = f"""
british|British|General British|United Kingdom|🇬🇧|A general British accent with no strong regional sound.|No R sound after a vowel: “car” is “kah”;“Bath” usually has a long “ah”;A clear T in careful speech
rp|RP|Received Pronunciation|England|{ENG}|The traditional accent of British broadcasting and dictionaries. It does not belong to one region.|No R sound after a vowel: “car” is “kah”;Long “ah” in “bath” and “grass”;A clear T in “water”
estuary|Estuary English|London and the South East|England|{ENG}|Common in the South East. It sits between RP and Cockney.|T at the end of a word often becomes a catch in the throat;L at the end of a word sounds like “w”: “milk” is close to “miwk”;Long “ah” in “bath”
cockney|Cockney|East London|England|{ENG}|The traditional working-class accent of East London.|H is often dropped: “house” is “’ouse”;“Th” can become “f” or “v”: “think” is “fink”;T between vowels becomes a catch in the throat
mle|Multicultural London English|London|England|{ENG}|A modern London accent, first heard among young people, with influence from Caribbean, African and Asian English.|Shorter, simpler vowels in “face” and “goat”;“Th” can become “d” or “t”;A more even rhythm
west-country|West Country|South West England|England|{ENG}|Heard in areas such as Somerset, Devon and Cornwall.|A strong R after vowels: “farm”;Long, slow vowels
brummie|Brummie|Birmingham|England|{ENG}|The accent of Birmingham in the West Midlands.|“Price” moves towards “proyce”;“Cup” has a vowel close to “coop” but short;Sentences often fall in pitch
yorkshire|Yorkshire|Yorkshire|England|{ENG}|A northern accent with many local forms.|“The” can become a short “t’”;Short A in “bath”;“Cup” and “put” have the same vowel
manc|Mancunian|Manchester|England|{ENG}|The accent of Manchester.|A final “-er” or “-y” sound is open and strong;Short A in “bath”;“Cup” and “put” have the same vowel
scouse|Scouse|Liverpool|England|{ENG}|The accent of Liverpool, with Irish and Welsh influence.|K can sound breathy, like the end of “loch”;“Fair” and “fur” can sound the same;Pitch moves up and down a lot
geordie|Geordie|Newcastle and Tyneside|England|{ENG}|The accent of Newcastle upon Tyne.|Statements often rise in pitch at the end;“Town” can be “toon”;Short A in “bath”
welsh|Welsh English|Wales|Wales|{WAL}|English as spoken in Wales, with influence from the Welsh language.|Pitch rises and falls in a musical way;Long, clear consonants in the middle of words;R is often tapped
scottish|Scottish|Scottish Standard English|Scotland|{SCO}|The standard accent of Scotland.|R is pronounced after vowels: “car”;“Pull” and “pool” often sound the same;“Wh” can be different from “w”: “which” and “witch”
glasgow|Glaswegian|Glasgow|Scotland|{SCO}|The accent of Glasgow. It is fast, and it can be hard for new listeners.|T between vowels often becomes a catch in the throat;R after a vowel can be soft;“Th” can become “h” or “f” in casual speech
edinburgh|Edinburgh|Edinburgh|Scotland|{SCO}|The accent of Edinburgh. Educated speech there is close to Scottish Standard English.|R is pronounced after vowels;Pure, short vowels in “face” and “goat”
highland|Highland|Scottish Highlands|Scotland|{SCO}|A clear, soft accent with influence from Scottish Gaelic.|R is pronounced after vowels;Breath before P, T and K;An even, gentle melody
northern-irish|Northern Irish|Northern Ireland|Northern Ireland|🇬🇧|The accents of Northern Ireland. Belfast is the best known.|R is pronounced after vowels;“Now” moves towards “nigh”;Statements often rise at the end
irish|Irish|Ireland|Ireland|🇮🇪|English as spoken in Ireland. Dublin and the west sound quite different.|R is pronounced after vowels;“Th” can become a soft “t” or “d”;T at the end of a word is soft and breathy
general-american|General American|United States|United States|🇺🇸|The accent of most American national media.|R is pronounced after vowels: “car”;T between vowels sounds like a quick D: “water”;Short A in “bath”
new-york|New York|New York City|United States|🇺🇸|The traditional accent of New York City.|“Coffee” has a high, round vowel: “caw-fee”;R after a vowel can disappear in older speech
boston|Boston|Boston, Massachusetts|United States|🇺🇸|The traditional accent of eastern New England.|R after a vowel is often dropped: “park” is “pahk”;“Cot” and “caught” often sound the same
southern-us|Southern American|The American South|United States|🇺🇸|A family of accents from Texas to Virginia.|“Ride” moves towards “rahd”;“Pin” and “pen” can sound the same;Vowels are long and slow
african-american|African American English|United States|United States|🇺🇸|A variety with its own grammar and sound rules, spoken by many African Americans.|“Ride” moves towards “rahd”;Consonants at the end of words can be reduced;R after a vowel can be soft
californian|Californian|California|United States|🇺🇸|A West Coast accent, close to General American.|“Cot” and “caught” sound the same;“Goose” is said further forward in the mouth;A low, creaky voice at the end of sentences is common
canadian|Canadian|Canada|Canada|🇨🇦|Close to General American, with a few clear differences.|“About” has a higher vowel before T;“Cot” and “caught” sound the same;R is pronounced after vowels
australian|Australian|Australia|Australia|🇦🇺|Accents run from broad to cultivated. Most speakers are between the two.|“Day” moves towards “die”;No R sound after a vowel;Statements can rise at the end
new-zealand|New Zealand|New Zealand|New Zealand|🇳🇿|Similar to Australian, but some short vowels are different.|“Fish” is close to “fush”;“Pen” is close to “pin”;No R sound after a vowel in most areas
south-african|South African|South Africa|South Africa|🇿🇦|South African English, with influence from Afrikaans and other languages.|“Park” has a round, back vowel;“Kit” has two different vowels in different words;P, T and K have little breath
indian|Indian|General Indian English|India|🇮🇳|The widely understood standard of Indian English.|T and D are made with the tongue curled back;V and W can sound the same;Each syllable has a more equal length
north-indian|North Indian|North India|India|🇮🇳|Indian English with influence from Hindi, Punjabi and related languages.|T and D are made with the tongue curled back;A short vowel can come before “sp” or “st”: “i-school”;Each syllable has a more equal length
south-indian|South Indian|South India|India|🇮🇳|Indian English with influence from Telugu, Tamil, Kannada or Malayalam.|A “y” or “w” sound can start a word: “yem” for the letter M;Double consonants are held longer;Each syllable has a more equal length
singaporean|Singaporean|Singapore|Singapore|🇸🇬|Singapore English, with influence from Chinese languages, Malay and Tamil.|Each syllable has a more equal length;Consonants at the end of words can be reduced;Long and short vowels can sound the same
nigerian|Nigerian|Nigeria|Nigeria|🇳🇬|Nigerian English, with influence from Yoruba, Igbo, Hausa and others.|Pitch marks important syllables;Fewer reduced vowels: small words are said in full;“Th” can become “t” or “d”
jamaican|Jamaican|Jamaica|Jamaica|🇯🇲|Jamaican English, close to Jamaican Creole in casual speech.|“Th” can become “t” or “d”;H can be dropped or added;“Face” has a pure or falling vowel
"""
out = []
for row in ROWS.strip().splitlines():
    i, name, region, country, flag, about, listen = row.split("|")
    out.append(dict(id=i, name=name, region=region, country=country, flag=flag, about=about, listenFor=listen.split(";")))
assert len({a["id"] for a in out}) == len(out)
Path(__file__).parent.parent.joinpath("Shadow/accents.json").write_text(json.dumps(out, ensure_ascii=False, indent=1))
print(len(out), "accents")
