//
//  CountryPoliticalProfileDirectory.swift
//  EagleEye
//
//  Curated political-process summaries for a starter set of bundled
//  countries, shown in `CountryDetailSheet` (see `DistrictMapView.swift`)
//  when tapping a country outline on the world map. Mirrors
//  `CountryLeaderDirectory`'s bundled-lookup pattern.
//
//  Started as a deliberately varied G20-plus-outliers cross-section to
//  prove out the detail sheet end-to-end, then filled in region by region
//  (Europe, Asia & Oceania, Africa, the Americas & Caribbean). A final
//  audit pass over the whole directory is left for follow-up curation;
//  `CountryDetailSheet` falls back to a "no profile on record yet" state
//  for any country not yet in this dictionary (currently just a handful
//  of dependent territories with no independent government, e.g. Puerto
//  Rico, the Falkland Islands, Greenland).
//
//  Like `CountryLeaderDirectory`, this is a hand-curated snapshot rather
//  than a live feed. Unlike leader names, a country's government
//  structure (how the executive/legislature/judiciary are organized)
//  changes far less often, so this data should stay accurate much longer —
//  but it's still worth an occasional spot-check rather than treating it
//  as permanently current.
//
//  Catalogued alongside the app's other curated snapshots in
//  `docs/CuratedDataInventory.md`.
//

import Foundation

enum CountryPoliticalProfileDirectory {
    /// When this directory's contents were last audited end-to-end. Surfaced
    /// in `CountryDetailSheet` so users know the political-process summaries
    /// are a periodically hand-refreshed snapshot, not a live feed, and
    /// checked by `CuratedDirectoryFreshnessTests`, which fails once it is
    /// more than six months stale.
    static let lastVerified = Calendar.current.date(from: DateComponents(year: 2026, month: 8)) ?? .distantPast

    /// Political-process summary, keyed by `CountryBoundary.id` (ISO
    /// 3166-1 alpha-3).
    static let profilesByCountryID: [String: CountryPoliticalProfile] = [
        "USA": CountryPoliticalProfile(
            countryID: "USA",
            governmentType: "Federal presidential constitutional republic",
            executiveBranch: "The president is directly elected (via the Electoral College) to a four-year term, serving as both head of state and head of government, capped at two elected terms.",
            legislativeBranch: "A bicameral Congress: a 100-seat Senate (two per state, six-year terms) and a 435-seat House of Representatives (apportioned by population, two-year terms).",
            judicialBranch: "An independent federal judiciary topped by a nine-justice Supreme Court, nominated by the president and confirmed by the Senate to serve for life."
        ),
        "GBR": CountryPoliticalProfile(
            countryID: "GBR",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The monarch is head of state in a largely ceremonial role; the prime minister, typically the leader of the House of Commons' largest party, heads the government and appoints the Cabinet.",
            legislativeBranch: "A bicameral Parliament: the elected House of Commons (650 seats) and the largely unelected House of Lords (life peers, hereditary peers, and bishops).",
            judicialBranch: "An independent judiciary topped by the UK Supreme Court, with justices appointed by the monarch on the advice of an independent selection commission."
        ),
        "FRA": CountryPoliticalProfile(
            countryID: "FRA",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president (five-year term) sets national policy and appoints a prime minister, who runs day-to-day government and answers to Parliament.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly (577 seats) and the indirectly elected Senate, chosen by local officials.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Council reviewing laws' constitutionality and a Council of State overseeing administrative matters."
        ),
        "DEU": CountryPoliticalProfile(
            countryID: "DEU",
            governmentType: "Federal parliamentary republic",
            executiveBranch: "The chancellor, elected by the Bundestag, heads the government; the president is a largely ceremonial head of state elected by a special Federal Convention.",
            legislativeBranch: "A bicameral legislature: the directly elected Bundestag and the Bundesrat, whose members represent the 16 state governments.",
            judicialBranch: "An independent judiciary topped by the Federal Constitutional Court, whose judges are elected jointly by the Bundestag and Bundesrat."
        ),
        "CHN": CountryPoliticalProfile(
            countryID: "CHN",
            governmentType: "Unitary one-party socialist republic",
            executiveBranch: "The Chinese Communist Party's general secretary (concurrently state president) holds ultimate authority; the premier, appointed by the National People's Congress, runs the State Council's day-to-day administration.",
            legislativeBranch: "The National People's Congress is the nominal top state body, elected indirectly through provincial congresses and meeting briefly once a year; most authority sits with the Party's Politburo Standing Committee.",
            judicialBranch: "Courts operate under Communist Party oversight rather than as an independent branch, with the Supreme People's Court at the top of the system."
        ),
        "RUS": CountryPoliticalProfile(
            countryID: "RUS",
            governmentType: "Federal semi-presidential republic",
            executiveBranch: "A directly elected president holds broad executive power over defense and foreign policy and appoints a prime minister to run domestic administration, subject to Duma confirmation.",
            legislativeBranch: "A bicameral Federal Assembly: the directly elected State Duma and the Federation Council, representing the country's federal regions.",
            judicialBranch: "A judiciary nominally independent but subject to significant executive influence, topped by the Constitutional Court and Supreme Court."
        ),
        "IND": CountryPoliticalProfile(
            countryID: "IND",
            governmentType: "Federal parliamentary republic",
            executiveBranch: "The prime minister, leader of the party or coalition commanding a Lok Sabha majority, heads the government; the president is a largely ceremonial head of state elected by an electoral college of legislators.",
            legislativeBranch: "A bicameral Parliament: the directly elected Lok Sabha (House of the People) and the indirectly elected Rajya Sabha (Council of States), representing the states.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the president on the recommendation of a collegium of senior judges."
        ),
        "JPN": CountryPoliticalProfile(
            countryID: "JPN",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The emperor is a symbolic head of state with no political power; the prime minister, elected by the Diet from among its members, heads the government.",
            legislativeBranch: "A bicameral Diet: the more powerful House of Representatives and the House of Councillors, both directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose chief justice is appointed by the emperor on Cabinet nomination and whose other justices are appointed by the Cabinet."
        ),
        "BRA": CountryPoliticalProfile(
            countryID: "BRA",
            governmentType: "Federal presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, renewable once.",
            legislativeBranch: "A bicameral National Congress: the directly elected Chamber of Deputies (apportioned by state population) and the Federal Senate (three senators per state).",
            judicialBranch: "An independent judiciary topped by the Supreme Federal Court, whose justices are nominated by the president and confirmed by the Senate."
        ),
        "CAN": CountryPoliticalProfile(
            countryID: "CAN",
            governmentType: "Federal parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor general; the prime minister, leader of the party commanding a House of Commons majority, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Commons and the appointed Senate, whose members are named by the governor general on the prime minister's advice.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Canada, whose justices are appointed by the governor general on the prime minister's advice."
        ),
        "AUS": CountryPoliticalProfile(
            countryID: "AUS",
            governmentType: "Federal parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor-general; the prime minister, leader of the party commanding a House of Representatives majority, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Representatives and the directly elected Senate, with equal representation per state.",
            judicialBranch: "An independent judiciary topped by the High Court of Australia, whose justices are appointed by the governor-general on the government's advice."
        ),
        "MEX": CountryPoliticalProfile(
            countryID: "MEX",
            governmentType: "Federal presidential republic",
            executiveBranch: "A directly elected president serves a single six-year term as both head of state and head of government.",
            legislativeBranch: "A bicameral Congress: the directly elected Chamber of Deputies and the directly elected Senate, representing the states.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose justices are nominated by the president and confirmed by the Senate."
        ),
        "ITA": CountryPoliticalProfile(
            countryID: "ITA",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The prime minister, appointed by the president and confirmed by Parliament, heads the government; the president is a largely ceremonial head of state elected by Parliament and regional delegates.",
            legislativeBranch: "A bicameral Parliament: the directly elected Chamber of Deputies and the directly elected Senate, with near-equal powers.",
            judicialBranch: "An independent judiciary topped by the Constitutional Court, whose judges are appointed jointly by the president, Parliament, and the judiciary itself."
        ),
        "KOR": CountryPoliticalProfile(
            countryID: "KOR",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves a single five-year term as head of state and head of government, appointing a prime minister to assist in running the Cabinet.",
            legislativeBranch: "A unicameral National Assembly, directly elected to four-year terms.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court that rules on the constitutionality of laws."
        ),
        "IDN": CountryPoliticalProfile(
            countryID: "IDN",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term, renewable once.",
            legislativeBranch: "A bicameral People's Consultative Assembly: the directly elected House of Representatives and the House of Regional Representatives.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court that rules on the constitutionality of laws."
        ),
        "SAU": CountryPoliticalProfile(
            countryID: "SAU",
            governmentType: "Unitary absolute monarchy",
            executiveBranch: "The king is both head of state and head of government, ruling by royal decree with the assistance of an appointed Council of Ministers.",
            legislativeBranch: "An appointed Consultative Assembly (Shura Council) advises the king on legislation but cannot pass binding laws on its own.",
            judicialBranch: "Courts apply Sharia-based law under the king's ultimate authority, with judges appointed by royal decree."
        ),
        "ZAF": CountryPoliticalProfile(
            countryID: "ZAF",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by the National Assembly from among its members, serves as both head of state and head of government.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the National Council of Provinces, representing the provinces.",
            judicialBranch: "An independent judiciary topped by the Constitutional Court, whose judges are appointed by the president from a list nominated by the Judicial Service Commission."
        ),
        "TUR": CountryPoliticalProfile(
            countryID: "TUR",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing the Cabinet without a separate prime minister.",
            legislativeBranch: "A unicameral Grand National Assembly, directly elected to five-year terms.",
            judicialBranch: "A judiciary formally independent but with judges and prosecutors overseen by a council whose members are substantially appointed by the president and Parliament."
        ),
        "ARG": CountryPoliticalProfile(
            countryID: "ARG",
            governmentType: "Federal presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, renewable once.",
            legislativeBranch: "A bicameral National Congress: the directly elected Chamber of Deputies and the directly elected Senate, representing the provinces.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose justices are nominated by the president and confirmed by the Senate."
        ),
        "ESP": CountryPoliticalProfile(
            countryID: "ESP",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king is a largely ceremonial head of state; the prime minister, invested by the Congress of Deputies, heads the government.",
            legislativeBranch: "A bicameral Cortes Generales: the directly elected Congress of Deputies and the mostly directly elected Senate.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court ruling on the constitutionality of laws."
        ),
        "JOR": CountryPoliticalProfile(
            countryID: "JOR",
            governmentType: "Unitary constitutional monarchy",
            executiveBranch: "The king is head of state with broad executive authority, including appointing the prime minister, who heads the Cabinet and day-to-day government.",
            legislativeBranch: "A bicameral National Assembly: the directly elected House of Representatives and the Senate, whose members are appointed by the king.",
            judicialBranch: "An independent judiciary topped by the Court of Cassation, with judges appointed by royal decree on the Judicial Council's recommendation."
        ),
        "SWZ": CountryPoliticalProfile(
            countryID: "SWZ",
            governmentType: "Unitary absolute monarchy",
            executiveBranch: "The king is both head of state and head of government, appointing the prime minister and Cabinet and holding final authority over legislation.",
            legislativeBranch: "A bicameral Parliament, most of whose members are elected on a non-party basis, with the remainder appointed by the king; it advises but cannot override royal authority.",
            judicialBranch: "Courts operate under both Roman-Dutch statutory law and Swazi customary law, with judges appointed by the king."
        ),
        "PRK": CountryPoliticalProfile(
            countryID: "PRK",
            governmentType: "Unitary one-party socialist state",
            executiveBranch: "The Workers' Party of Korea's general secretary holds ultimate authority as supreme leader; a nominal premier oversees the Cabinet's administration.",
            legislativeBranch: "The Supreme People's Assembly is the nominal legislature, elected from single-candidate slates and meeting briefly to ratify Party decisions.",
            judicialBranch: "Courts operate under Workers' Party oversight rather than as an independent branch, with the Central Court at the top of the system."
        ),
        "ISR": CountryPoliticalProfile(
            countryID: "ISR",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The prime minister, typically the leader of the party or coalition commanding a Knesset majority, heads the government; the president is a largely ceremonial head of state elected by the Knesset.",
            legislativeBranch: "A unicameral Knesset (120 seats), elected by nationwide proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by a committee of judges, lawmakers, and bar representatives."
        ),
        "EGY": CountryPoliticalProfile(
            countryID: "EGY",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a prime minister to run the Cabinet.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Representatives and the partly elected, partly appointed Senate.",
            judicialBranch: "A judiciary formally independent, topped by the Court of Cassation and a separate Supreme Constitutional Court."
        ),
        "NGA": CountryPoliticalProfile(
            countryID: "NGA",
            governmentType: "Federal presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, renewable once.",
            legislativeBranch: "A bicameral National Assembly: the directly elected House of Representatives and the directly elected Senate, representing the states.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the president on the recommendation of the National Judicial Council."
        ),
        "UKR": CountryPoliticalProfile(
            countryID: "UKR",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president sets foreign and defense policy and appoints a prime minister, subject to parliamentary approval, to run domestic government.",
            legislativeBranch: "A unicameral Verkhovna Rada (450 seats), elected by a mix of party-list and constituency seats.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court ruling on the constitutionality of laws."
        ),
        "NLD": CountryPoliticalProfile(
            countryID: "NLD",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king is a largely ceremonial head of state; the prime minister, typically the leader of the largest coalition party, heads the government.",
            legislativeBranch: "A bicameral States General: the directly elected House of Representatives and the indirectly elected Senate, chosen by provincial legislators.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the monarch from a list nominated by the House of Representatives."
        ),
        "CHE": CountryPoliticalProfile(
            countryID: "CHE",
            governmentType: "Federal semi-direct democratic republic",
            executiveBranch: "A seven-member Federal Council, elected by the Federal Assembly, jointly heads the government, with its presidency rotating annually among its members.",
            legislativeBranch: "A bicameral Federal Assembly: the directly elected National Council and the Council of States, representing the cantons; citizens can also force referendums on laws directly.",
            judicialBranch: "An independent judiciary topped by the Federal Supreme Court, whose judges are elected by the Federal Assembly."
        ),
        "SWE": CountryPoliticalProfile(
            countryID: "SWE",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king is a purely ceremonial head of state with no political power; the prime minister, approved by the Riksdag, heads the government.",
            legislativeBranch: "A unicameral Riksdag (349 seats), elected by nationwide proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are formally appointed by the government."
        ),
        "ALB": CountryPoliticalProfile(
            countryID: "ALB",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by Parliament, is a largely ceremonial head of state; the prime minister, leader of the party or coalition commanding a parliamentary majority, heads the government.",
            legislativeBranch: "A unicameral Kuvendi (140 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by a Supreme Court and separate Constitutional Court, with judges vetted and appointed by the High Judicial Council."
        ),
        "AUT": CountryPoliticalProfile(
            countryID: "AUT",
            governmentType: "Federal parliamentary republic",
            executiveBranch: "A directly elected president is head of state with mostly ceremonial but some reserve powers; the chancellor, typically the leader of the Nationalrat's largest party, heads the government.",
            legislativeBranch: "A bicameral Federal Assembly: the directly elected Nationalrat and the Bundesrat, representing the nine federal states.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court (Verfassungsgerichtshof) reviewing laws' constitutionality."
        ),
        "BEL": CountryPoliticalProfile(
            countryID: "BEL",
            governmentType: "Federal parliamentary constitutional monarchy",
            executiveBranch: "The king is a largely ceremonial head of state; the prime minister, typically the leader of the governing coalition, heads the government.",
            legislativeBranch: "A bicameral Federal Parliament: the directly elected Chamber of Representatives (150 seats) and a Senate mostly appointed by regional and community parliaments.",
            judicialBranch: "An independent judiciary topped by the Court of Cassation, with a separate Constitutional Court reviewing laws' constitutionality."
        ),
        "BGR": CountryPoliticalProfile(
            countryID: "BGR",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is head of state with limited powers, including appointing a caretaker government when needed; the prime minister, leader of the coalition commanding a National Assembly majority, heads the government.",
            legislativeBranch: "A unicameral National Assembly (240 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Cassation and a separate Supreme Administrative Court, with judges appointed by the Supreme Judicial Council."
        ),
        "BIH": CountryPoliticalProfile(
            countryID: "BIH",
            governmentType: "Federal parliamentary republic with a power-sharing tripartite presidency",
            executiveBranch: "A three-member presidency — one Bosniak, one Croat, one Serb, each directly elected and rotating the chairmanship — serves as collective head of state; a Council of Ministers, led by a chairman confirmed by Parliament, runs day-to-day government.",
            legislativeBranch: "A bicameral Parliamentary Assembly: the directly elected House of Representatives and the House of Peoples, whose members are chosen by the entity-level legislatures.",
            judicialBranch: "A Constitutional Court with both domestic judges and, uniquely, several international judges appointed to help arbitrate between the country's ethnic communities."
        ),
        "BLR": CountryPoliticalProfile(
            countryID: "BLR",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A president elected in polls widely regarded as neither free nor fair holds sweeping executive power and appoints a prime minister to run the Council of Ministers.",
            legislativeBranch: "A bicameral National Assembly: the House of Representatives, elected in races tightly controlled by the state, and the Council of the Republic, chosen partly by local councils and partly by presidential appointment.",
            judicialBranch: "A judiciary that is nominally independent but subject to substantial presidential control, topped by the Supreme Court."
        ),
        "CYP": CountryPoliticalProfile(
            countryID: "CYP",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a Council of Ministers.",
            legislativeBranch: "A unicameral House of Representatives, directly elected; the seats reserved for Turkish Cypriots have gone unfilled since the island's division in 1963.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the president on the Supreme Council of Judicature's recommendation."
        ),
        "CZE": CountryPoliticalProfile(
            countryID: "CZE",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is head of state with mostly ceremonial but some appointive powers; the prime minister, typically the leader of the Chamber of Deputies' largest coalition, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected Chamber of Deputies (200 seats) and the directly elected Senate (81 seats, staggered six-year terms).",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court reviewing laws' constitutionality and a Supreme Court topping the ordinary courts."
        ),
        "DNK": CountryPoliticalProfile(
            countryID: "DNK",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The monarch is a largely ceremonial head of state; the prime minister, typically the leader of the governing coalition, heads the government.",
            legislativeBranch: "A unicameral Folketing (179 seats, including members representing Greenland and the Faroe Islands), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the monarch on ministerial recommendation."
        ),
        "EST": CountryPoliticalProfile(
            countryID: "EST",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by Parliament (or a broader electoral college if Parliament deadlocks), is a largely ceremonial head of state; the prime minister, typically the leader of the governing coalition, heads the government.",
            legislativeBranch: "A unicameral Riigikogu (101 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose chief justice is nominated by the president and confirmed by the Riigikogu."
        ),
        "FIN": CountryPoliticalProfile(
            countryID: "FIN",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president leads foreign and security policy alongside the government but is otherwise largely ceremonial; the prime minister, typically the leader of the governing coalition, runs day-to-day government.",
            legislativeBranch: "A unicameral Eduskunta (200 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary split between a Supreme Court and a separate Supreme Administrative Court, with judges appointed by the president."
        ),
        "GRC": CountryPoliticalProfile(
            countryID: "GRC",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by Parliament, is a largely ceremonial head of state; the prime minister, typically the leader of the Hellenic Parliament's largest party, heads the government.",
            legislativeBranch: "A unicameral Hellenic Parliament (300 seats), directly elected under a reinforced proportional system that awards a seat bonus to the leading party.",
            judicialBranch: "An independent judiciary split across three supreme courts — the Council of State, the Court of Cassation, and the Court of Audit — with judges appointed by the president on Cabinet's recommendation."
        ),
        "HRV": CountryPoliticalProfile(
            countryID: "HRV",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is head of state with influence over foreign and defense policy but is otherwise largely ceremonial; the prime minister, typically the leader of the Croatian Parliament's largest coalition, heads the government.",
            legislativeBranch: "A unicameral Croatian Parliament (Sabor, around 150 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed by the National Judicial Council."
        ),
        "HUN": CountryPoliticalProfile(
            countryID: "HUN",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by the National Assembly, is a largely ceremonial head of state; the prime minister, typically the leader of the National Assembly's largest party, holds most executive power.",
            legislativeBranch: "A unicameral National Assembly (199 seats), directly elected by a mixed constituency and party-list system.",
            judicialBranch: "A judiciary formally independent, topped by the Curia (supreme court) and a separate Constitutional Court, though recent court and judicial-appointment reforms have drawn European Union rule-of-law scrutiny."
        ),
        "IRL": CountryPoliticalProfile(
            countryID: "IRL",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is a largely ceremonial head of state; the Taoiseach (prime minister), nominated by the Dáil and typically leading a coalition, heads the government.",
            legislativeBranch: "A bicameral Oireachtas: the directly elected Dáil Éireann and the mostly indirectly elected Seanad Éireann.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the president on the government's advice."
        ),
        "ISL": CountryPoliticalProfile(
            countryID: "ISL",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is a largely ceremonial head of state; the prime minister, typically the leader of the governing coalition, heads the government.",
            legislativeBranch: "A unicameral Althing (63 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the minister of justice on the Judicial Appointments Committee's recommendation."
        ),
        "KOS": CountryPoliticalProfile(
            countryID: "KOS",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by the Assembly, is a largely ceremonial head of state; the prime minister, typically the leader of the Assembly's largest coalition, heads the government.",
            legislativeBranch: "A unicameral Assembly of Kosovo (120 seats, including seats reserved for ethnic minorities), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed by the president on the Kosovo Judicial Council's nomination."
        ),
        "LTU": CountryPoliticalProfile(
            countryID: "LTU",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president leads foreign and security policy and can veto legislation; the prime minister, nominated by the president and approved by the Seimas, runs day-to-day government.",
            legislativeBranch: "A unicameral Seimas (141 seats), directly elected by a mixed constituency and party-list system.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court reviewing laws' constitutionality and judges appointed by the president with Seimas approval."
        ),
        "LUX": CountryPoliticalProfile(
            countryID: "LUX",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The grand duke is a largely ceremonial head of state; the prime minister, typically the leader of the governing coalition, heads the government.",
            legislativeBranch: "A unicameral Chamber of Deputies (60 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Superior Court of Justice, whose judges are appointed by the grand duke."
        ),
        "LVA": CountryPoliticalProfile(
            countryID: "LVA",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by the Saeima, is a largely ceremonial head of state; the prime minister, typically the leader of the Saeima's largest coalition, heads the government.",
            legislativeBranch: "A unicameral Saeima (100 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court reviewing laws' constitutionality and judges elected by the Saeima."
        ),
        "MDA": CountryPoliticalProfile(
            countryID: "MDA",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president has some foreign-policy influence but is largely ceremonial; the prime minister, typically the leader of the Parliament's largest coalition, heads the government.",
            legislativeBranch: "A unicameral Parliament (101 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court reviewing laws' constitutionality and judges appointed by the president on the Superior Council of Magistracy's nomination."
        ),
        "MKD": CountryPoliticalProfile(
            countryID: "MKD",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is a largely ceremonial head of state; the prime minister, typically the leader of the Assembly's largest coalition, heads the government.",
            legislativeBranch: "A unicameral Assembly (120 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed by the Judicial Council."
        ),
        "MNE": CountryPoliticalProfile(
            countryID: "MNE",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is a largely ceremonial head of state; the prime minister, typically the leader of the Parliament's largest coalition, heads the government.",
            legislativeBranch: "A unicameral Parliament (81 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed by the Judicial Council."
        ),
        "NOR": CountryPoliticalProfile(
            countryID: "NOR",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king is a largely ceremonial head of state; the prime minister, typically the leader of the governing coalition, heads the government.",
            legislativeBranch: "A unicameral Storting (169 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the king in council on the Judicial Appointments Board's recommendation."
        ),
        "POL": CountryPoliticalProfile(
            countryID: "POL",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president holds veto power and leads foreign and defense policy; the prime minister, nominated by the president and approved by the Sejm, runs day-to-day government.",
            legislativeBranch: "A bicameral Parliament: the directly elected Sejm (460 seats) and the directly elected Senate (100 seats).",
            judicialBranch: "A judiciary formally independent, topped by the Supreme Court and a separate Constitutional Tribunal, though recent judicial-appointment reforms have drawn European Union rule-of-law scrutiny."
        ),
        "PRT": CountryPoliticalProfile(
            countryID: "PRT",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president can dissolve Parliament and veto legislation; the prime minister, typically the leader of the Assembly's largest coalition, runs day-to-day government.",
            legislativeBranch: "A unicameral Assembly of the Republic (230 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court reviewing laws' constitutionality and a Supreme Court of Justice topping the ordinary courts."
        ),
        "ROU": CountryPoliticalProfile(
            countryID: "ROU",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president leads foreign and defense policy and nominates the prime minister; the prime minister, typically the leader of the Parliament's largest coalition, runs day-to-day government.",
            legislativeBranch: "A bicameral Parliament: the directly elected Chamber of Deputies and the directly elected Senate.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court reviewing laws' constitutionality and a High Court of Cassation and Justice topping the ordinary courts."
        ),
        "SRB": CountryPoliticalProfile(
            countryID: "SRB",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president formally holds foreign and defense powers and wields substantial de facto influence beyond that ceremonial role; the prime minister, typically the leader of the National Assembly's largest coalition, runs day-to-day government.",
            legislativeBranch: "A unicameral National Assembly (250 seats), directly elected by proportional representation.",
            judicialBranch: "A judiciary formally independent, topped by the Supreme Court of Cassation, with judges appointed by the High Judicial Council."
        ),
        "SVK": CountryPoliticalProfile(
            countryID: "SVK",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is head of state with mostly ceremonial but some appointive powers; the prime minister, typically the leader of the National Council's largest coalition, heads the government.",
            legislativeBranch: "A unicameral National Council (150 seats), directly elected by proportional representation.",
            judicialBranch: "An independent judiciary, with a separate Constitutional Court reviewing laws' constitutionality and judges appointed by the president on the Judicial Council's nomination."
        ),
        "SVN": CountryPoliticalProfile(
            countryID: "SVN",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "A directly elected president is a largely ceremonial head of state; the prime minister, typically the leader of the National Assembly's largest coalition, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly, which holds most legislative power, and the indirectly elected National Council, representing social, economic, and local interests in an advisory role.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court reviewing laws' constitutionality."
        ),
        "AFG": CountryPoliticalProfile(
            countryID: "AFG",
            governmentType: "Unrecognized Islamic emirate under Taliban rule",
            executiveBranch: "The Taliban's supreme leader holds ultimate religious and political authority from outside the capital; a Taliban-appointed prime minister and caretaker Cabinet run day-to-day administration, with no elections held since the 2021 takeover.",
            legislativeBranch: "No elected legislature exists; the Taliban's supreme leader issues decrees advised by an inner council of religious scholars.",
            judicialBranch: "Courts apply the Taliban's interpretation of Sharia law, with judges appointed by the movement rather than through an independent process."
        ),
        "ARE": CountryPoliticalProfile(
            countryID: "ARE",
            governmentType: "Federal absolute monarchy",
            executiveBranch: "The president, hereditary ruler of Abu Dhabi, is head of state and is chosen by the Federal Supreme Council of the seven emirate rulers; the prime minister, hereditary ruler of Dubai, heads the Cabinet.",
            legislativeBranch: "A partly elected, partly appointed Federal National Council advises on legislation but cannot independently pass binding laws.",
            judicialBranch: "Federal and emirate-level courts operate under rulers' appointment, with the Federal Supreme Court as the highest federal judicial authority."
        ),
        "ARM": CountryPoliticalProfile(
            countryID: "ARM",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by the National Assembly, is a largely ceremonial head of state; the prime minister, typically the leader of the Assembly's largest coalition, heads the government.",
            legislativeBranch: "A unicameral National Assembly, directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Court of Cassation, with a separate Constitutional Court reviewing laws' constitutionality."
        ),
        "AZE": CountryPoliticalProfile(
            countryID: "AZE",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds sweeping executive power in polls widely regarded as neither free nor fair, appointing a prime minister to run the Cabinet.",
            legislativeBranch: "A unicameral National Assembly (Milli Majlis), elected in races tightly controlled by the ruling party.",
            judicialBranch: "A judiciary nominally independent but subject to substantial presidential influence, topped by the Supreme Court."
        ),
        "BGD": CountryPoliticalProfile(
            countryID: "BGD",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by Parliament, is a largely ceremonial head of state; the prime minister, leader of the Jatiya Sangsad's largest party, holds most executive power.",
            legislativeBranch: "A unicameral Jatiya Sangsad (300 directly elected seats plus reserved women's seats), directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose chief justice and judges are appointed by the president."
        ),
        "BRN": CountryPoliticalProfile(
            countryID: "BRN",
            governmentType: "Unitary absolute monarchy",
            executiveBranch: "The sultan is both head of state and head of government, ruling by decree and holding the additional role of prime minister himself.",
            legislativeBranch: "A mostly appointed Legislative Council advises the sultan on legislation but cannot override his authority.",
            judicialBranch: "Courts apply a mix of English common law and Sharia law, with judges appointed under the sultan's authority."
        ),
        "BTN": CountryPoliticalProfile(
            countryID: "BTN",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king is head of state with significant reserve influence; the prime minister, leader of the National Assembly's largest party, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the National Council, mostly directly elected with a few royal appointees.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the king."
        ),
        "GEO": CountryPoliticalProfile(
            countryID: "GEO",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, chosen by an electoral college of parliamentarians and regional representatives since a 2017 constitutional reform, is a largely ceremonial head of state; the prime minister, typically the leader of Parliament's largest party, heads the government.",
            legislativeBranch: "A unicameral Parliament, directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court reviewing laws' constitutionality."
        ),
        "IRN": CountryPoliticalProfile(
            countryID: "IRN",
            governmentType: "Unitary theocratic republic",
            executiveBranch: "A Supreme Leader, chosen by the Assembly of Experts, holds ultimate authority over the military, judiciary, and state media; a directly elected president, with candidates vetted by the Guardian Council, heads the government subject to the Supreme Leader's oversight.",
            legislativeBranch: "A unicameral Islamic Consultative Assembly (Majlis), directly elected from candidates vetted by the Guardian Council.",
            judicialBranch: "A judiciary headed by a chief justice appointed by the Supreme Leader, applying Sharia-based law."
        ),
        "IRQ": CountryPoliticalProfile(
            countryID: "IRQ",
            governmentType: "Federal parliamentary republic",
            executiveBranch: "The president, elected by the Council of Representatives, is a largely ceremonial head of state; the prime minister, typically nominated by the largest parliamentary bloc, heads the government.",
            legislativeBranch: "A unicameral Council of Representatives, directly elected with seats reserved for minority communities.",
            judicialBranch: "An independent judiciary topped by the Federal Supreme Court, which also rules on the constitutionality of laws."
        ),
        "KAZ": CountryPoliticalProfile(
            countryID: "KAZ",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds substantial executive power and appoints a prime minister to run the Cabinet.",
            legislativeBranch: "A bicameral Parliament: the directly elected Mazhilis and the Senate, chosen partly by regional assemblies and partly by presidential appointment.",
            judicialBranch: "A judiciary nominally independent but with significant presidential influence over appointments, topped by the Supreme Court."
        ),
        "KGZ": CountryPoliticalProfile(
            countryID: "KGZ",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds broad executive authority, strengthened by a 2021 constitutional overhaul, and appoints a Cabinet chairman to run day-to-day government.",
            legislativeBranch: "A unicameral Supreme Council (Jogorku Kenesh), directly elected.",
            judicialBranch: "A judiciary formally independent, topped by the Supreme Court, with judges appointed through a Council of Judges nomination process."
        ),
        "KHM": CountryPoliticalProfile(
            countryID: "KHM",
            governmentType: "Unitary parliamentary constitutional monarchy under dominant one-party rule",
            executiveBranch: "The king is a largely ceremonial head of state, chosen by a Royal Throne Council; the prime minister, leader of the long-ruling Cambodian People's Party, holds most executive power.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the mostly indirectly elected Senate, both dominated by the ruling party.",
            judicialBranch: "A judiciary formally independent but subject to substantial executive influence, topped by the Supreme Court."
        ),
        "KWT": CountryPoliticalProfile(
            countryID: "KWT",
            governmentType: "Unitary constitutional emirate",
            executiveBranch: "The emir is hereditary head of state with broad executive authority and appoints a prime minister, typically a senior member of the ruling family, to head the Cabinet.",
            legislativeBranch: "A unicameral National Assembly, directly elected and holding more independent legislative power than most Gulf legislatures, though the emir can dissolve it.",
            judicialBranch: "Courts operate under appointments made by Emiri decree, with the Court of Cassation at the top of the system."
        ),
        "LAO": CountryPoliticalProfile(
            countryID: "LAO",
            governmentType: "Unitary one-party socialist republic",
            executiveBranch: "The Lao People's Revolutionary Party's general secretary, concurrently state president, holds ultimate authority; the prime minister runs the government's day-to-day administration.",
            legislativeBranch: "The National Assembly is the nominal legislature, with candidates selected through a process controlled by the Party.",
            judicialBranch: "Courts operate under Party oversight rather than as an independent branch, with the People's Supreme Court at the top of the system."
        ),
        "LBN": CountryPoliticalProfile(
            countryID: "LBN",
            governmentType: "Unitary parliamentary republic with confessional power-sharing",
            executiveBranch: "By constitutional convention the president, elected by Parliament, is a Maronite Christian, and the prime minister, appointed by the president and confirmed by Parliament, is a Sunni Muslim who runs day-to-day government.",
            legislativeBranch: "A unicameral Parliament, directly elected with seats allocated evenly between Christian and Muslim confessional groups.",
            judicialBranch: "A judiciary formally independent but subject to significant sectarian and political influence, with a separate Constitutional Council reviewing laws' constitutionality."
        ),
        "LKA": CountryPoliticalProfile(
            countryID: "LKA",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a prime minister to assist in running the Cabinet.",
            legislativeBranch: "A unicameral Parliament, directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the president on the Constitutional Council's recommendation."
        ),
        "MMR": CountryPoliticalProfile(
            countryID: "MMR",
            governmentType: "Military-ruled state under a State Administration Council",
            executiveBranch: "Since seizing power in a 2021 coup, the military's commander-in-chief has headed a State Administration Council holding executive authority, having deposed the elected civilian government.",
            legislativeBranch: "The elected Assembly of the Union has been suspended since the coup, with legislative and executive power concentrated in the military council.",
            judicialBranch: "Courts, topped by the Supreme Court, operate under substantial military oversight since the 2021 takeover."
        ),
        "MNG": CountryPoliticalProfile(
            countryID: "MNG",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president holds authority over foreign and security policy but is otherwise limited by Parliament; the prime minister, typically the leader of the State Great Khural's majority, runs day-to-day government.",
            legislativeBranch: "A unicameral State Great Khural, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed through the General Council of Courts."
        ),
        "MYS": CountryPoliticalProfile(
            countryID: "MYS",
            governmentType: "Federal parliamentary constitutional monarchy",
            executiveBranch: "The Yang di-Pertuan Agong, a largely ceremonial head of state, is elected for a five-year term by and among the nine hereditary state rulers; the prime minister, leader of the House of Representatives' majority, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Representatives and the Senate, whose members are chosen by state legislatures and federal appointment.",
            judicialBranch: "An independent judiciary topped by the Federal Court, whose judges are appointed by the monarch on the prime minister's advice."
        ),
        "NPL": CountryPoliticalProfile(
            countryID: "NPL",
            governmentType: "Federal parliamentary republic",
            executiveBranch: "The president, elected by an electoral college, is a largely ceremonial head of state; the prime minister, typically the leader of the House of Representatives' largest coalition, heads the government.",
            legislativeBranch: "A bicameral Federal Parliament: the directly elected House of Representatives and the National Assembly, chosen by provincial assemblies and presidential appointment.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed through the Judicial Council."
        ),
        "NZL": CountryPoliticalProfile(
            countryID: "NZL",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor-general; the prime minister, leader of the House of Representatives' majority, heads the government.",
            legislativeBranch: "A unicameral House of Representatives, elected by a mixed-member proportional system.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the governor-general on the government's advice."
        ),
        "OMN": CountryPoliticalProfile(
            countryID: "OMN",
            governmentType: "Unitary absolute monarchy",
            executiveBranch: "The sultan is both head of state and head of government, ruling by decree and directly appointing the Cabinet.",
            legislativeBranch: "A bicameral Council of Oman: the elected, advisory Consultative Assembly and the appointed State Council.",
            judicialBranch: "Courts operate under the sultan's authority via the Supreme Judicial Council, which appoints and oversees judges."
        ),
        "PAK": CountryPoliticalProfile(
            countryID: "PAK",
            governmentType: "Federal parliamentary republic",
            executiveBranch: "The president, elected by an electoral college, is a largely ceremonial head of state; the prime minister, leader of the National Assembly's majority, holds most executive power.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, chosen by the provincial assemblies.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed through a Judicial Commission."
        ),
        "PHL": CountryPoliticalProfile(
            countryID: "PHL",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves a single six-year term as both head of state and head of government.",
            legislativeBranch: "A bicameral Congress: the Senate, elected nationwide, and the House of Representatives, elected by district and party-list seats.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the president from nominees of the Judicial and Bar Council."
        ),
        "PSX": CountryPoliticalProfile(
            countryID: "PSX",
            governmentType: "Semi-autonomous territories under the Palestinian Authority, with no fully sovereign government",
            executiveBranch: "The Palestinian Authority's president, whose term has continued without a new election since 2005, appoints a prime minister; governance has been split since 2007 between the Fatah-led Authority administering parts of the West Bank and Hamas administering Gaza.",
            legislativeBranch: "The Palestinian Legislative Council, last elected in 2006, has not functioned since the Fatah-Hamas split, leaving most law made by presidential decree.",
            judicialBranch: "A limited, divided judiciary operates separately in Authority- and Hamas-administered areas, alongside Israeli military courts in parts of the West Bank."
        ),
        "QAT": CountryPoliticalProfile(
            countryID: "QAT",
            governmentType: "Unitary absolute monarchy",
            executiveBranch: "The emir is hereditary head of state and head of government, ruling with an appointed prime minister and Cabinet.",
            legislativeBranch: "An advisory Shura Council, partly elected and partly appointed, can propose and review legislation but cannot override the emir.",
            judicialBranch: "Courts operate under appointments made through the Supreme Judiciary Council, subject to the emir's ultimate authority."
        ),
        "SYR": CountryPoliticalProfile(
            countryID: "SYR",
            governmentType: "Transitional republic, reorganizing since the Assad government's fall in late 2024",
            executiveBranch: "A transitional president, declared in early 2025 after the armed opposition's offensive ended over five decades of Assad family rule, leads the government under an interim constitutional declaration adopted in March 2025; a full permanent constitution remains years away.",
            legislativeBranch: "A transitional People's Assembly seats 210 members on a renewable term — most chosen via indirect elections held in late 2025 through an electoral college, with the remainder directly appointed by the president — while seats in areas still stabilizing after renewed unrest remain vacant pending later voting.",
            judicialBranch: "The judiciary is being reconstituted alongside the rest of the transitional state, with pre-existing courts continuing to operate in the interim."
        ),
        "THA": CountryPoliticalProfile(
            countryID: "THA",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king is head of state with significant ceremonial and reserve authority; the prime minister, chosen by the House of Representatives, heads the government, in a system that has seen recurring periods of military intervention.",
            legislativeBranch: "A bicameral National Assembly: the directly elected House of Representatives and a Senate chosen through a restricted professional-group election process.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court ruling on the constitutionality of laws."
        ),
        "TJK": CountryPoliticalProfile(
            countryID: "TJK",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds sweeping executive power in a tightly controlled political system and appoints a prime minister to run the Cabinet.",
            legislativeBranch: "A bicameral Assembly: the directly elected Assembly of Representatives and the National Assembly, chosen by local councils and presidential appointment.",
            judicialBranch: "A judiciary subject to substantial presidential influence, topped by the Supreme Court."
        ),
        "TKM": CountryPoliticalProfile(
            countryID: "TKM",
            governmentType: "Unitary presidential republic under dominant one-party rule",
            executiveBranch: "A directly elected president holds near-absolute executive power in one of the world's most tightly controlled political systems, appointing the Cabinet directly.",
            legislativeBranch: "A unicameral Assembly (Mejlis) is elected in races tightly controlled by the ruling party.",
            judicialBranch: "Courts are appointed by and subordinate to the president, with no meaningful judicial independence."
        ),
        "TLS": CountryPoliticalProfile(
            countryID: "TLS",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president shares executive authority with the government and can veto legislation; the prime minister, typically the leader of Parliament's largest coalition, runs day-to-day government.",
            legislativeBranch: "A unicameral National Parliament, directly elected by proportional representation.",
            judicialBranch: "A Court of Appeal serves as the highest court pending the establishment of a permanent Supreme Court, with judges appointed through the Superior Council for the Judiciary."
        ),
        "TWN": CountryPoliticalProfile(
            countryID: "TWN",
            governmentType: "Semi-presidential republic",
            executiveBranch: "A directly elected president serves as head of state and appoints a premier to head the Executive Yuan and run day-to-day government.",
            legislativeBranch: "A unicameral Legislative Yuan, directly elected.",
            judicialBranch: "An independent Judicial Yuan, including a Constitutional Court, whose justices are nominated by the president and confirmed by the Legislative Yuan."
        ),
        "UZB": CountryPoliticalProfile(
            countryID: "UZB",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds sweeping executive power and appoints a prime minister to run the Cabinet.",
            legislativeBranch: "A bicameral Supreme Assembly: the directly elected Legislative Chamber and the Senate, chosen by regional councils and presidential appointment.",
            judicialBranch: "A judiciary subject to substantial executive influence, topped by the Supreme Court."
        ),
        "VNM": CountryPoliticalProfile(
            countryID: "VNM",
            governmentType: "Unitary one-party socialist republic",
            executiveBranch: "The Communist Party's general secretary holds top political authority; the president serves as a largely ceremonial head of state while the prime minister runs the government's day-to-day administration.",
            legislativeBranch: "The National Assembly is the nominal legislature, with most candidates vetted through a process controlled by the Party.",
            judicialBranch: "Courts operate under Party oversight rather than as an independent branch, with the Supreme People's Court at the top of the system."
        ),
        "YEM": CountryPoliticalProfile(
            countryID: "YEM",
            governmentType: "Internationally recognized presidential republic contested by a rival administration amid ongoing civil war",
            executiveBranch: "A Presidential Leadership Council exercises executive authority for the internationally recognized government in areas outside Houthi control, while the Houthi movement runs a parallel administration over Sanaa and much of the north.",
            legislativeBranch: "The House of Representatives has not convened as a unified body since the civil war began in 2014-2015.",
            judicialBranch: "The court system is split along the same lines as the conflict, with separate judiciaries operating in government- and Houthi-held territory."
        ),
        "FJI": CountryPoliticalProfile(
            countryID: "FJI",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected by Parliament, is a largely ceremonial head of state; the prime minister, leader of Parliament's majority, heads the government.",
            legislativeBranch: "A unicameral Parliament, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the president on the Judicial Service Commission's recommendation."
        ),
        "PNG": CountryPoliticalProfile(
            countryID: "PNG",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor-general; the prime minister, leader of the National Parliament's majority, heads the government.",
            legislativeBranch: "A unicameral National Parliament, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed through the Judicial and Legal Services Commission."
        ),
        "SLB": CountryPoliticalProfile(
            countryID: "SLB",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor-general; the prime minister, elected by the National Parliament from among its members, heads the government.",
            legislativeBranch: "A unicameral National Parliament, directly elected.",
            judicialBranch: "An independent judiciary topped by the High Court, whose judges are appointed by the governor-general on the Judicial and Legal Service Commission's advice."
        ),
        "VUT": CountryPoliticalProfile(
            countryID: "VUT",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, chosen by an electoral college of Parliament and provincial council presidents, is a largely ceremonial head of state; the prime minister, elected by Parliament from among its members, heads the government.",
            legislativeBranch: "A unicameral Parliament, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed through the Judicial Service Commission."
        ),
        "DZA": CountryPoliticalProfile(
            countryID: "DZA",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president holds substantial executive power over foreign and defense policy and appoints a prime minister to run day-to-day government.",
            legislativeBranch: "A bicameral Parliament: the directly elected National People's Assembly and the Council of the Nation, chosen partly by local officials and partly by presidential appointment.",
            judicialBranch: "A judiciary formally independent but with significant executive influence, topped by a Supreme Court and a separate Constitutional Court."
        ),
        "AGO": CountryPoliticalProfile(
            countryID: "AGO",
            governmentType: "Unitary presidential republic",
            executiveBranch: "The leader of the party that wins the most seats in the National Assembly automatically becomes president, serving as both head of state and head of government rather than through a separate direct election.",
            legislativeBranch: "A unicameral National Assembly, directly elected by proportional representation.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the president on the Superior Council of Judiciary's recommendation."
        ),
        "BEN": CountryPoliticalProfile(
            countryID: "BEN",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term, renewable once.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court reviewing laws' constitutionality."
        ),
        "BWA": CountryPoliticalProfile(
            countryID: "BWA",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, elected indirectly by the National Assembly from among its members rather than by direct popular vote, serves as both head of state and head of government.",
            legislativeBranch: "A National Assembly, directly elected, advised by a House of Chiefs representing traditional leadership.",
            judicialBranch: "An independent judiciary topped by the Court of Appeal, with judges appointed by the president on the Judicial Service Commission's recommendation."
        ),
        "BFA": CountryPoliticalProfile(
            countryID: "BFA",
            governmentType: "Military-ruled transitional state",
            executiveBranch: "Since seizing power in a 2022 coup, a military captain has led a transitional government as president, with the prior constitution suspended and no elections held since.",
            legislativeBranch: "An appointed Transitional Legislative Assembly stands in for an elected parliament pending a return to civilian rule.",
            judicialBranch: "Courts continue to operate but under substantial oversight from the transitional military authorities."
        ),
        "BDI": CountryPoliticalProfile(
            countryID: "BDI",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a seven-year term, appointing a prime minister to assist in running government.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, both structured to balance representation between the country's ethnic communities.",
            judicialBranch: "A judiciary nominally independent but operating within a tightly controlled political system, topped by the Supreme Court."
        ),
        "CMR": CountryPoliticalProfile(
            countryID: "CMR",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds dominant executive power and appoints a prime minister to run day-to-day administration.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, mostly chosen by regional councils with some presidential appointees.",
            judicialBranch: "A judiciary formally independent but subject to substantial executive influence, topped by the Supreme Court."
        ),
        "CAF": CountryPoliticalProfile(
            countryID: "CAF",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a prime minister to run the Cabinet.",
            legislativeBranch: "A unicameral National Assembly, directly elected, though its reach outside the capital has been strained by an ongoing conflict with armed groups controlling parts of the country.",
            judicialBranch: "Courts, topped by the Supreme Court and a separate Constitutional Court, operate with limited independence amid continued instability."
        ),
        "TCD": CountryPoliticalProfile(
            countryID: "TCD",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds broad executive power and appoints a prime minister, following a 2021-2024 military-led transition after the previous president's death.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and a newly established Senate created under the 2023 constitution.",
            judicialBranch: "A judiciary formally independent but subject to significant executive influence, topped by the Supreme Court."
        ),
        "COD": CountryPoliticalProfile(
            countryID: "COD",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president appoints a prime minister, who must command a majority in the National Assembly to run day-to-day government.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, chosen by the provincial assemblies.",
            judicialBranch: "A judiciary nominally independent, topped by the Constitutional Court and Court of Cassation, with state authority strained by ongoing conflict in the eastern provinces."
        ),
        "DJI": CountryPoliticalProfile(
            countryID: "DJI",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president, in office since 1999 after term limits were removed, serves as both head of state and head of government, appointing a prime minister to assist in administration.",
            legislativeBranch: "A unicameral National Assembly, directly elected in a system dominated by the ruling coalition.",
            judicialBranch: "A judiciary formally independent but with limited practical independence, topped by the Supreme Court."
        ),
        "GNQ": CountryPoliticalProfile(
            countryID: "GNQ",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president, in office since 1979 through polls widely regarded as neither free nor fair, holds sweeping executive power and appoints a prime minister to run the Cabinet.",
            legislativeBranch: "A bicameral Parliament: the Chamber of Deputies and the Senate, both directly elected but dominated by the long-ruling party.",
            judicialBranch: "A judiciary subject to substantial presidential control, topped by the Supreme Tribunal of Justice."
        ),
        "ERI": CountryPoliticalProfile(
            countryID: "ERI",
            governmentType: "Unitary one-party presidential state",
            executiveBranch: "The president, in office since independence in 1993, holds unchecked executive authority; no national elections have been held and the constitution ratified in 1997 has never been implemented.",
            legislativeBranch: "The National Assembly, last seated in the 1990s, has not convened in decades, leaving governance by presidential decree.",
            judicialBranch: "Courts operate as an arm of the executive rather than an independent branch, with no meaningful judicial independence."
        ),
        "ETH": CountryPoliticalProfile(
            countryID: "ETH",
            governmentType: "Federal parliamentary republic",
            executiveBranch: "The prime minister, chosen by the House of Peoples' Representatives majority, holds executive power; the president is a largely ceremonial head of state elected by a joint session of Parliament.",
            legislativeBranch: "A bicameral Federal Parliamentary Assembly: the directly elected House of Peoples' Representatives and the House of Federation, whose members are chosen by the regional state councils.",
            judicialBranch: "A judiciary topped by the Federal Supreme Court, formally independent but operating within a system of ethnic federalism strained by recent internal conflict."
        ),
        "GAB": CountryPoliticalProfile(
            countryID: "GAB",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as head of state and head of government, appointing a prime minister to run the Cabinet, under a new constitution adopted after the 2023 coup that ended over five decades of Bongo family rule.",
            legislativeBranch: "A bicameral Parliament — the National Assembly and the Senate — was reestablished under the new constitution following the transition's elections.",
            judicialBranch: "A judiciary topped by the Constitutional Court and Supreme Court, formally independent under the new constitutional order."
        ),
        "GMB": CountryPoliticalProfile(
            countryID: "GMB",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing the Cabinet.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the president on the Judicial Service Commission's recommendation."
        ),
        "GHA": CountryPoliticalProfile(
            countryID: "GHA",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, renewable once.",
            legislativeBranch: "A unicameral Parliament, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the president on the Judicial Council's recommendation and confirmed by Parliament."
        ),
        "GIN": CountryPoliticalProfile(
            countryID: "GIN",
            governmentType: "Military-ruled transitional state",
            executiveBranch: "Since seizing power in a 2021 coup, a junta leader has headed a transitional government as president, with the prior constitution suspended pending a return to elected civilian rule.",
            legislativeBranch: "An appointed National Transitional Council stands in for an elected parliament during the transition.",
            judicialBranch: "Courts continue to operate but under substantial oversight from the transitional military authorities."
        ),
        "GNB": CountryPoliticalProfile(
            countryID: "GNB",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "A directly elected president shares executive power with a prime minister, whom the president appoints and who is subject to the National People's Assembly's confidence — a balance that has repeatedly broken down into political crises and coups since independence.",
            legislativeBranch: "A unicameral National People's Assembly, directly elected.",
            judicialBranch: "A judiciary topped by the Supreme Court, with limited independence amid recurring political instability."
        ),
        "CIV": CountryPoliticalProfile(
            countryID: "CIV",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a prime minister to assist in running the Cabinet.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, chosen partly by local councils and partly by presidential appointment.",
            judicialBranch: "An independent judiciary topped by the Court of Cassation, with a separate Constitutional Council reviewing laws' constitutionality."
        ),
        "KEN": CountryPoliticalProfile(
            countryID: "KEN",
            governmentType: "Presidential republic with devolved counties",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term, renewable once, appointing Cabinet secretaries.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, representing the country's 47 counties.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed by the president on the Judicial Service Commission's recommendation."
        ),
        "LSO": CountryPoliticalProfile(
            countryID: "LSO",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king is a largely ceremonial head of state; the prime minister, leader of the National Assembly's majority, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, made up of principal chiefs and royal appointees.",
            judicialBranch: "An independent judiciary topped by the Court of Appeal, with judges appointed by the king on the prime minister's advice."
        ),
        "LBR": CountryPoliticalProfile(
            countryID: "LBR",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a six-year term.",
            legislativeBranch: "A bicameral Legislature: the directly elected House of Representatives and the directly elected Senate.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are nominated by the president and confirmed by the Senate."
        ),
        "LBY": CountryPoliticalProfile(
            countryID: "LBY",
            governmentType: "Divided state with no single unified government since 2011",
            executiveBranch: "A UN-recognized Government of National Unity, led by a prime minister, administers the west from Tripoli, while a rival administration backed by an eastern-based military commander contests authority over the rest of the country.",
            legislativeBranch: "A House of Representatives elected in 2014 sits in the east and disputes legitimacy with bodies aligned with the Tripoli government; long-promised unifying elections have repeatedly been delayed.",
            judicialBranch: "The court system remains fragmented along the same political and territorial divide as the rival governments."
        ),
        "MDG": CountryPoliticalProfile(
            countryID: "MDG",
            governmentType: "Transitional state, reorganizing since a late-2025 military-backed change of power",
            executiveBranch: "A transitional president, installed with military backing after the elected president's removal from office, leads an interim government pending a return to constitutional order.",
            legislativeBranch: "The prior elected legislature's status is unsettled during the transition, with a permanent framework for representation still to be determined.",
            judicialBranch: "Courts continue to operate but under the oversight of the transitional authorities."
        ),
        "MWI": CountryPoliticalProfile(
            countryID: "MWI",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Appeal, with the High Court handling most first-instance matters."
        ),
        "MLI": CountryPoliticalProfile(
            countryID: "MLI",
            governmentType: "Military-ruled transitional state",
            executiveBranch: "Since a pair of 2020-2021 coups, a junta leader has headed a transitional government as president, with a return to elected civilian rule repeatedly postponed.",
            legislativeBranch: "An appointed National Transitional Council stands in for an elected parliament during the transition.",
            judicialBranch: "Courts continue to operate but under substantial oversight from the transitional military authorities."
        ),
        "MRT": CountryPoliticalProfile(
            countryID: "MRT",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a prime minister to run the Cabinet.",
            legislativeBranch: "A unicameral National Assembly, directly elected, after a 2017 referendum abolished the previous Senate.",
            judicialBranch: "A judiciary formally independent but with some executive influence, topped by the Supreme Court."
        ),
        "MAR": CountryPoliticalProfile(
            countryID: "MAR",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The king holds substantial executive and religious authority beyond a ceremonial role, appointing the prime minister from the party that wins the most seats in the House of Representatives.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Representatives and the House of Councillors, chosen indirectly by local councils and professional bodies.",
            judicialBranch: "A judiciary formally independent, overseen by the Supreme Judicial Council, which the king chairs."
        ),
        "MOZ": CountryPoliticalProfile(
            countryID: "MOZ",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a prime minister to run the Cabinet.",
            legislativeBranch: "A unicameral Assembly of the Republic, directly elected, historically dominated by the ruling Frelimo party since independence.",
            judicialBranch: "A judiciary formally independent, topped by the Supreme Court, with substantial ruling-party influence."
        ),
        "NAM": CountryPoliticalProfile(
            countryID: "NAM",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the National Council, representing the country's regional councils.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose judges are appointed by the president on the Judicial Service Commission's recommendation."
        ),
        "NER": CountryPoliticalProfile(
            countryID: "NER",
            governmentType: "Military-ruled transitional state",
            executiveBranch: "Since seizing power in a 2023 coup, a junta leader has headed a transitional government as president, with the constitution suspended and the elected National Assembly dissolved.",
            legislativeBranch: "No elected legislature currently sits; the transitional military council governs by decree pending a new constitutional framework.",
            judicialBranch: "Courts continue to operate but under substantial oversight from the transitional military authorities."
        ),
        "COG": CountryPoliticalProfile(
            countryID: "COG",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president, in office for most of the period since 1979, holds dominant executive power and appoints a prime minister to run the Cabinet.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and the Senate, chosen by local councils.",
            judicialBranch: "A judiciary formally independent but with limited practical independence, topped by the Supreme Court."
        ),
        "RWA": CountryPoliticalProfile(
            countryID: "RWA",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president, in office since 2000, holds dominant executive power and appoints a prime minister to run the Cabinet.",
            legislativeBranch: "A bicameral Parliament: the Chamber of Deputies, elected through a mix of direct election and reserved seats, and the Senate, chosen through a mix of indirect election and appointment.",
            judicialBranch: "A judiciary formally independent, topped by the Supreme Court, operating within a tightly controlled political system."
        ),
        "SEN": CountryPoliticalProfile(
            countryID: "SEN",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing a prime minister to run the Cabinet.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Council reviewing laws' constitutionality."
        ),
        "SLE": CountryPoliticalProfile(
            countryID: "SLE",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term.",
            legislativeBranch: "A Parliament made up mostly of directly elected members alongside seats reserved for paramount chiefs.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, whose justices are appointed by the president on the Judicial and Legal Service Commission's recommendation."
        ),
        "SOM": CountryPoliticalProfile(
            countryID: "SOM",
            governmentType: "Federal parliamentary republic, still consolidating state authority",
            executiveBranch: "The president, elected indirectly by Parliament, appoints a prime minister who must win Parliament's confidence to run day-to-day government.",
            legislativeBranch: "A bicameral Federal Parliament: the House of the People and the Upper House, representing the federal member states — both currently chosen mostly through clan-based delegate processes rather than direct popular elections, given ongoing security constraints.",
            judicialBranch: "A judiciary formally independent but with limited reach, particularly in areas contested by the al-Shabaab insurgency."
        ),
        "SDS": CountryPoliticalProfile(
            countryID: "SDS",
            governmentType: "Federal presidential republic under a fragile transitional power-sharing government",
            executiveBranch: "The president shares executive authority with a first vice president under a 2018 peace agreement that ended a civil war, with promised elections repeatedly postponed.",
            legislativeBranch: "A Transitional National Legislative Assembly, seated by allocating members among the peace agreement's signatory parties rather than through a fresh direct election.",
            judicialBranch: "A judiciary topped by the Supreme Court, with limited independence amid continued political instability."
        ),
        "SDN": CountryPoliticalProfile(
            countryID: "SDN",
            governmentType: "Contested transitional state amid civil war since 2023",
            executiveBranch: "A military-led Transitional Sovereignty Council, chaired by an army general, exercises nominal executive authority for the government side, while the rival paramilitary Rapid Support Forces control large parts of the country and have declared a competing administration.",
            legislativeBranch: "No functioning national legislature currently sits amid the ongoing conflict.",
            judicialBranch: "The court system is fragmented along the same lines as the conflict, with limited functioning in contested areas."
        ),
        "TGO": CountryPoliticalProfile(
            countryID: "TGO",
            governmentType: "Unitary parliamentary republic, restructured under a 2024 constitutional overhaul",
            executiveBranch: "Executive authority now centers on the President of the Council of Ministers, elected by Parliament and held by the country's long-time former president; a separate, largely ceremonial president serves as head of state, also chosen by Parliament.",
            legislativeBranch: "A bicameral Parliament: the directly elected National Assembly and a Senate, mostly chosen by regional and local councils, introduced under the 2024 reform.",
            judicialBranch: "A judiciary formally independent but with limited practical independence, topped by the Supreme Court."
        ),
        "TUN": CountryPoliticalProfile(
            countryID: "TUN",
            governmentType: "Unitary presidential republic, after a 2022 constitution greatly expanded presidential power",
            executiveBranch: "A directly elected president holds dominant executive authority and appoints a prime minister who answers to the president rather than to Parliament.",
            legislativeBranch: "An Assembly of the Representatives of the People, directly elected, alongside a newer, indirectly elected National Council of Regions and Districts — both significantly weakened relative to the presidency under the 2022 constitution.",
            judicialBranch: "A judiciary nominally independent, though the president has moved to bring the Supreme Judicial Council under greater executive control."
        ),
        "UGA": CountryPoliticalProfile(
            countryID: "UGA",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president, in office since 1986, serves as both head of state and head of government.",
            legislativeBranch: "A Parliament made up mostly of directly elected members alongside seats reserved for women, youth, and other designated groups.",
            judicialBranch: "A judiciary formally independent, topped by the Supreme Court, with periodic executive pressure on its rulings."
        ),
        "TZA": CountryPoliticalProfile(
            countryID: "TZA",
            governmentType: "Unitary presidential republic (a union of mainland Tanganyika and semi-autonomous Zanzibar)",
            executiveBranch: "A directly elected union president serves as both head of state and head of government, appointing a prime minister; Zanzibar retains its own president and government for internal matters under the union arrangement.",
            legislativeBranch: "A unicameral National Assembly, directly elected, alongside a separate Zanzibar House of Representatives handling the archipelago's internal affairs.",
            judicialBranch: "A judiciary formally independent, topped by the Court of Appeal."
        ),
        "ZMB": CountryPoliticalProfile(
            countryID: "ZMB",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government, appointing Cabinet ministers from among elected legislators.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Constitutional Court and Supreme Court."
        ),
        "ZWE": CountryPoliticalProfile(
            countryID: "ZWE",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president holds dominant executive power under the long-ruling ZANU-PF party, serving as both head of state and head of government.",
            legislativeBranch: "A bicameral Parliament: the National Assembly, mostly directly elected with some reserved women's seats, and the Senate, made up of directly elected members, traditional chiefs, and presidential appointees.",
            judicialBranch: "A judiciary nominally independent, topped by the Constitutional Court and Supreme Court, subject to substantial executive influence."
        ),
        "BLZ": CountryPoliticalProfile(
            countryID: "BLZ",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor-general; the prime minister, leader of the House of Representatives' majority, heads the government.",
            legislativeBranch: "A bicameral National Assembly: the directly elected House of Representatives and a Senate mostly appointed on the advice of the prime minister and opposition leader.",
            judicialBranch: "An independent judiciary topped by the Court of Appeal, with the Caribbean Court of Justice serving as the final court of appeal."
        ),
        "BOL": CountryPoliticalProfile(
            countryID: "BOL",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term.",
            legislativeBranch: "A bicameral Plurinational Legislative Assembly: the Chamber of Deputies and the Chamber of Senators, both directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court and Plurinational Constitutional Court, whose justices are unusually chosen by direct popular election from candidates preselected by the Assembly."
        ),
        "CHL": CountryPoliticalProfile(
            countryID: "CHL",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, with no immediate reelection.",
            legislativeBranch: "A bicameral National Congress: the directly elected Chamber of Deputies and the directly elected Senate.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with a separate Constitutional Court reviewing laws' constitutionality."
        ),
        "COL": CountryPoliticalProfile(
            countryID: "COL",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a single four-year term, reelection having been abolished in 2015.",
            legislativeBranch: "A bicameral Congress: the directly elected Senate and Chamber of Representatives.",
            judicialBranch: "An independent judiciary split across several high courts — the Supreme Court of Justice, Council of State, and Constitutional Court — each with its own appointment process."
        ),
        "CRI": CountryPoliticalProfile(
            countryID: "CRI",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, with no immediate reelection; Costa Rica has maintained no standing military since 1948.",
            legislativeBranch: "A unicameral Legislative Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose magistrates are elected by the Legislative Assembly."
        ),
        "CUB": CountryPoliticalProfile(
            countryID: "CUB",
            governmentType: "Unitary one-party socialist republic",
            executiveBranch: "The Communist Party of Cuba's first secretary holds ultimate political authority; the president, chosen by the National Assembly rather than directly elected, heads the state and government.",
            legislativeBranch: "A unicameral National Assembly of People's Power, elected from candidates vetted by Party-aligned nominating commissions.",
            judicialBranch: "Courts operate under Communist Party oversight rather than as an independent branch, with the People's Supreme Court at the top of the system."
        ),
        "DOM": CountryPoliticalProfile(
            countryID: "DOM",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, renewable once.",
            legislativeBranch: "A bicameral National Congress: the directly elected Chamber of Deputies and the directly elected Senate.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose judges are chosen by the National Council of the Magistracy."
        ),
        "ECU": CountryPoliticalProfile(
            countryID: "ECU",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the National Court of Justice, with judges selected through the Council of the Judiciary."
        ),
        "SLV": CountryPoliticalProfile(
            countryID: "SLV",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term; a controversial 2021 Supreme Court reinterpretation, following the governing party's mass removal of judges, cleared the way for consecutive reelection.",
            legislativeBranch: "A unicameral Legislative Assembly, directly elected and currently dominated by the governing Nuevas Ideas party.",
            judicialBranch: "A judiciary formally independent, topped by the Supreme Court of Justice, though its 2021 mass magistrate replacement by the governing party's legislative majority drew significant rule-of-law concerns."
        ),
        "GTM": CountryPoliticalProfile(
            countryID: "GTM",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, with no reelection.",
            legislativeBranch: "A unicameral Congress of the Republic, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose magistrates are elected by Congress from candidates nominated by a postulation committee."
        ),
        "GUY": CountryPoliticalProfile(
            countryID: "GUY",
            governmentType: "Unitary semi-presidential republic",
            executiveBranch: "The president is the top candidate of whichever party's list wins the most National Assembly seats, rather than being separately directly elected, and serves as both head of state and head of government; a prime minister assists in running the Cabinet.",
            legislativeBranch: "A unicameral National Assembly, directly elected by nationwide proportional representation.",
            judicialBranch: "An independent judiciary topped domestically by the Court of Appeal, with the Caribbean Court of Justice serving as the final court of appeal."
        ),
        "HTI": CountryPoliticalProfile(
            countryID: "HTI",
            governmentType: "Transitional state with no elected government since 2021",
            executiveBranch: "A Transitional Presidential Council, formed in 2024 after the president's assassination and the collapse of orderly succession, exercises presidential authority collectively alongside an appointed prime minister, amid continued gang control of much of the capital.",
            legislativeBranch: "Parliament has not functioned since the terms of nearly all elected legislators expired in January 2020 with no replacement election held; laws are issued by decree of the transitional executive.",
            judicialBranch: "Courts continue to operate but with severely limited reach amid the ongoing security crisis."
        ),
        "HND": CountryPoliticalProfile(
            countryID: "HND",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a four-year term, with no reelection — a limit whose attempted circumvention triggered the 2009 constitutional crisis and coup.",
            legislativeBranch: "A unicameral National Congress, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose magistrates are elected by the National Congress from candidates nominated by a proposal board."
        ),
        "JAM": CountryPoliticalProfile(
            countryID: "JAM",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor-general; the prime minister, leader of the House of Representatives' majority, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Representatives and a Senate appointed mostly on the prime minister's advice, with a minority named by the opposition leader.",
            judicialBranch: "An independent judiciary topped domestically by the Court of Appeal, with the UK Privy Council still serving as the final court of appeal."
        ),
        "NIC": CountryPoliticalProfile(
            countryID: "NIC",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president, ruling alongside a co-president spouse and with term limits abolished, holds sweeping executive power in polls widely regarded as neither free nor fair.",
            legislativeBranch: "A unicameral National Assembly, elected in races tightly controlled by the ruling Sandinista party after most opposition candidates were barred or jailed.",
            judicialBranch: "A judiciary subject to substantial executive control, topped by the Supreme Court of Justice."
        ),
        "PAN": CountryPoliticalProfile(
            countryID: "PAN",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term, with no immediate reelection.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose justices are appointed by the president's Cabinet Council and ratified by the National Assembly."
        ),
        "PRY": CountryPoliticalProfile(
            countryID: "PRY",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term, with no reelection.",
            legislativeBranch: "A bicameral Congress: the directly elected Chamber of Deputies and the directly elected Chamber of Senators.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose justices are nominated by a Council of Magistrates and confirmed by the Senate."
        ),
        "PER": CountryPoliticalProfile(
            countryID: "PER",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term, with no immediate reelection; frequent impeachments and successions in recent years have made the office notably unstable.",
            legislativeBranch: "A unicameral Congress, directly elected.",
            judicialBranch: "An independent judiciary topped by the Supreme Court, with judges appointed through the National Board of Justice."
        ),
        "SUR": CountryPoliticalProfile(
            countryID: "SUR",
            governmentType: "Unitary parliamentary presidential republic",
            executiveBranch: "The president, elected by the National Assembly (or a broader United People's Assembly if the Assembly cannot reach the required supermajority), serves as both head of state and head of government.",
            legislativeBranch: "A unicameral National Assembly, directly elected.",
            judicialBranch: "An independent judiciary topped by the Court of Justice, whose judges are appointed by the president on the National Assembly's recommendation."
        ),
        "BHS": CountryPoliticalProfile(
            countryID: "BHS",
            governmentType: "Unitary parliamentary constitutional monarchy",
            executiveBranch: "The British monarch is head of state, represented domestically by a governor-general; the prime minister, leader of the House of Assembly's majority, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Assembly and a Senate appointed on the advice of the prime minister and opposition leader.",
            judicialBranch: "An independent judiciary topped domestically by the Court of Appeal, with the UK Privy Council still serving as the final court of appeal."
        ),
        "TTO": CountryPoliticalProfile(
            countryID: "TTO",
            governmentType: "Unitary parliamentary republic",
            executiveBranch: "The president, chosen by an Electoral College of both houses of Parliament, is a largely ceremonial head of state; the prime minister, leader of the House of Representatives' majority, heads the government.",
            legislativeBranch: "A bicameral Parliament: the directly elected House of Representatives and a Senate appointed by the president, government, and opposition.",
            judicialBranch: "An independent judiciary topped domestically by the Court of Appeal, with the UK Privy Council still serving as the final court of appeal."
        ),
        "URY": CountryPoliticalProfile(
            countryID: "URY",
            governmentType: "Unitary presidential republic",
            executiveBranch: "A directly elected president serves as both head of state and head of government for a five-year term, with no immediate reelection.",
            legislativeBranch: "A bicameral General Assembly: the directly elected Chamber of Representatives and the directly elected Chamber of Senators.",
            judicialBranch: "An independent judiciary topped by the Supreme Court of Justice, whose members are appointed by the General Assembly."
        ),
        "VEN": CountryPoliticalProfile(
            countryID: "VEN",
            governmentType: "Federal presidential republic",
            executiveBranch: "A president elected in polls widely regarded as neither free nor fair, most recently the disputed 2024 election, holds sweeping executive power as both head of state and head of government.",
            legislativeBranch: "A unicameral National Assembly, elected in a system the opposition and independent observers regard as heavily tilted toward the ruling party.",
            judicialBranch: "A judiciary nominally independent but substantially controlled by the executive, topped by the Supreme Tribunal of Justice."
        ),
    ]

    /// The curated profile on record for a country, if any.
    static func profile(forCountryID id: String) -> CountryPoliticalProfile? {
        profilesByCountryID[id]
    }
}
