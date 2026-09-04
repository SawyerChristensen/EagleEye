//
//  CountryLeaderDirectory.swift
//  EagleEye
//
//  Curated current head of state/government for each bundled country in
//  `WorldBoundaries.json`, for the world map's per-country leader
//  annotation (see `DistrictMapView`'s world-zoom overlay). Mirrors
//  `CountryFlagDirectory`'s bundled-lookup pattern.
//
//  A handful of `WorldBoundaries.json` entries are dependent territories
//  without their own head of state/government and are left out: French
//  Southern and Antarctic Lands (ATF), the Falkland Islands (FLK),
//  Greenland (GRL), New Caledonia (NCL), Puerto Rico (PRI), and Western
//  Sahara (SAH, disputed between Morocco and the Polisario-led Sahrawi
//  Arab Democratic Republic with no single settled government). Also
//  left out, matching `CountryFlagDirectory`'s precedent: Antarctica
//  (ATA, no government), Northern Cyprus (CYN), and Somaliland (SOL) —
//  both de facto self-governing but without the standard international
//  recognition the rest of this dataset assumes.
//
//  For countries with both a head of state and a separate head of
//  government, this lists whichever office holds the operative political
//  leadership (see `CountryLeader`'s header for the rule).
//
//  This is a hand-curated snapshot, not a live feed — there's no free,
//  keyless API that tracks world leaders the way LegiScan tracks state
//  legislatures. World leaders change more often (elections, coups,
//  resignations, reshuffles) than this file will be revisited, so treat
//  it as best-effort and expect drift; it should be spot-checked and
//  refreshed periodically rather than trusted as always-current.
//
//  Catalogued alongside the app's other curated snapshots in
//  `docs/CuratedDataInventory.md`.
//

import Foundation

enum CountryLeaderDirectory {
    /// When this directory's contents were last audited end-to-end. Surfaced
    /// in `CountryDetailSheet` so users know the leader data is a periodically
    /// hand-refreshed snapshot, not a live feed, and checked by
    /// `CuratedDirectoryFreshnessTests`, which fails once it is more than six
    /// months stale.
    static let lastVerified = Calendar.current.date(from: DateComponents(year: 2026, month: 8)) ?? .distantPast

    /// Current leader, keyed by `CountryBoundary.id` (ISO 3166-1 alpha-3).
    static let leadersByCountryID: [String: CountryLeader] = [
        "AFG": CountryLeader(countryID: "AFG", name: "Hibatullah Akhundzada", title: "Supreme Leader"),
        "AGO": CountryLeader(countryID: "AGO", name: "João Lourenço", title: "President"),
        "ALB": CountryLeader(countryID: "ALB", name: "Edi Rama", title: "Prime Minister"),
        "ARE": CountryLeader(countryID: "ARE", name: "Mohamed bin Zayed Al Nahyan", title: "President"),
        "ARG": CountryLeader(countryID: "ARG", name: "Javier Milei", title: "President"),
        "ARM": CountryLeader(countryID: "ARM", name: "Nikol Pashinyan", title: "Prime Minister"),
        "AUS": CountryLeader(countryID: "AUS", name: "Anthony Albanese", title: "Prime Minister"),
        "AUT": CountryLeader(countryID: "AUT", name: "Christian Stocker", title: "Chancellor"),
        "AZE": CountryLeader(countryID: "AZE", name: "Ilham Aliyev", title: "President"),
        "BDI": CountryLeader(countryID: "BDI", name: "Évariste Ndayishimiye", title: "President"),
        "BEL": CountryLeader(countryID: "BEL", name: "Bart De Wever", title: "Prime Minister"),
        "BEN": CountryLeader(countryID: "BEN", name: "Patrice Talon", title: "President"),
        "BFA": CountryLeader(countryID: "BFA", name: "Ibrahim Traoré", title: "President (Transitional)"),
        "BGD": CountryLeader(countryID: "BGD", name: "Muhammad Yunus", title: "Chief Adviser"),
        "BGR": CountryLeader(countryID: "BGR", name: "Rosen Zhelyazkov", title: "Prime Minister"),
        "BHS": CountryLeader(countryID: "BHS", name: "Philip Davis", title: "Prime Minister"),
        "BIH": CountryLeader(countryID: "BIH", name: "Borjana Krišto", title: "Chair of the Council of Ministers"),
        "BLR": CountryLeader(countryID: "BLR", name: "Alexander Lukashenko", title: "President"),
        "BLZ": CountryLeader(countryID: "BLZ", name: "Johnny Briceño", title: "Prime Minister"),
        "BOL": CountryLeader(countryID: "BOL", name: "Rodrigo Paz Pereira", title: "President"),
        "BRA": CountryLeader(countryID: "BRA", name: "Luiz Inácio Lula da Silva", title: "President"),
        "BRN": CountryLeader(countryID: "BRN", name: "Hassanal Bolkiah", title: "Sultan"),
        "BTN": CountryLeader(countryID: "BTN", name: "Tshering Tobgay", title: "Prime Minister"),
        "BWA": CountryLeader(countryID: "BWA", name: "Duma Boko", title: "President"),
        "CAF": CountryLeader(countryID: "CAF", name: "Faustin-Archange Touadéra", title: "President"),
        "CAN": CountryLeader(countryID: "CAN", name: "Mark Carney", title: "Prime Minister"),
        "CHE": CountryLeader(countryID: "CHE", name: "Karin Keller-Sutter", title: "President of the Confederation"),
        "CHL": CountryLeader(countryID: "CHL", name: "José Antonio Kast", title: "President"),
        "CHN": CountryLeader(countryID: "CHN", name: "Xi Jinping", title: "President"),
        "CIV": CountryLeader(countryID: "CIV", name: "Alassane Ouattara", title: "President"),
        "CMR": CountryLeader(countryID: "CMR", name: "Paul Biya", title: "President"),
        "COD": CountryLeader(countryID: "COD", name: "Félix Tshisekedi", title: "President"),
        "COG": CountryLeader(countryID: "COG", name: "Denis Sassou Nguesso", title: "President"),
        "COL": CountryLeader(countryID: "COL", name: "Gustavo Petro", title: "President"),
        "CRI": CountryLeader(countryID: "CRI", name: "Rodrigo Chaves Robles", title: "President"),
        "CUB": CountryLeader(countryID: "CUB", name: "Miguel Díaz-Canel", title: "President"),
        "CYP": CountryLeader(countryID: "CYP", name: "Nikos Christodoulides", title: "President"),
        "CZE": CountryLeader(countryID: "CZE", name: "Andrej Babiš", title: "Prime Minister"),
        "DEU": CountryLeader(countryID: "DEU", name: "Friedrich Merz", title: "Chancellor"),
        "DJI": CountryLeader(countryID: "DJI", name: "Ismaïl Omar Guelleh", title: "President"),
        "DNK": CountryLeader(countryID: "DNK", name: "Mette Frederiksen", title: "Prime Minister"),
        "DOM": CountryLeader(countryID: "DOM", name: "Luis Abinader", title: "President"),
        "DZA": CountryLeader(countryID: "DZA", name: "Abdelmadjid Tebboune", title: "President"),
        "ECU": CountryLeader(countryID: "ECU", name: "Daniel Noboa", title: "President"),
        "EGY": CountryLeader(countryID: "EGY", name: "Abdel Fattah el-Sisi", title: "President"),
        "ERI": CountryLeader(countryID: "ERI", name: "Isaias Afwerki", title: "President"),
        "ESP": CountryLeader(countryID: "ESP", name: "Pedro Sánchez", title: "Prime Minister"),
        "EST": CountryLeader(countryID: "EST", name: "Kristen Michal", title: "Prime Minister"),
        "ETH": CountryLeader(countryID: "ETH", name: "Abiy Ahmed", title: "Prime Minister"),
        "FIN": CountryLeader(countryID: "FIN", name: "Alexander Stubb", title: "President"),
        "FJI": CountryLeader(countryID: "FJI", name: "Sitiveni Rabuka", title: "Prime Minister"),
        "FRA": CountryLeader(countryID: "FRA", name: "Emmanuel Macron", title: "President"),
        "GAB": CountryLeader(countryID: "GAB", name: "Brice Oligui Nguema", title: "President"),
        "GBR": CountryLeader(countryID: "GBR", name: "Keir Starmer", title: "Prime Minister"),
        "GEO": CountryLeader(countryID: "GEO", name: "Irakli Kobakhidze", title: "Prime Minister"),
        "GHA": CountryLeader(countryID: "GHA", name: "John Mahama", title: "President"),
        "GIN": CountryLeader(countryID: "GIN", name: "Mamadi Doumbouya", title: "President"),
        "GMB": CountryLeader(countryID: "GMB", name: "Adama Barrow", title: "President"),
        "GNB": CountryLeader(countryID: "GNB", name: "Umaro Sissoco Embaló", title: "President"),
        "GNQ": CountryLeader(countryID: "GNQ", name: "Teodoro Obiang Nguema Mbasogo", title: "President"),
        "GRC": CountryLeader(countryID: "GRC", name: "Kyriakos Mitsotakis", title: "Prime Minister"),
        "GTM": CountryLeader(countryID: "GTM", name: "Bernardo Arévalo", title: "President"),
        "GUY": CountryLeader(countryID: "GUY", name: "Irfaan Ali", title: "President"),
        "HND": CountryLeader(countryID: "HND", name: "Nasry Asfura", title: "President"),
        "HRV": CountryLeader(countryID: "HRV", name: "Andrej Plenković", title: "Prime Minister"),
        "HTI": CountryLeader(countryID: "HTI", name: "Fritz Alphonse Jean", title: "President of the Transitional Presidential Council"),
        "HUN": CountryLeader(countryID: "HUN", name: "Viktor Orbán", title: "Prime Minister"),
        "IDN": CountryLeader(countryID: "IDN", name: "Prabowo Subianto", title: "President"),
        "IND": CountryLeader(countryID: "IND", name: "Narendra Modi", title: "Prime Minister"),
        "IRL": CountryLeader(countryID: "IRL", name: "Micheál Martin", title: "Taoiseach"),
        "IRN": CountryLeader(countryID: "IRN", name: "Masoud Pezeshkian", title: "President"),
        "IRQ": CountryLeader(countryID: "IRQ", name: "Mohammed Shia' Al Sudani", title: "Prime Minister"),
        "ISL": CountryLeader(countryID: "ISL", name: "Kristrún Frostadóttir", title: "Prime Minister"),
        "ISR": CountryLeader(countryID: "ISR", name: "Benjamin Netanyahu", title: "Prime Minister"),
        "ITA": CountryLeader(countryID: "ITA", name: "Giorgia Meloni", title: "Prime Minister"),
        "JAM": CountryLeader(countryID: "JAM", name: "Andrew Holness", title: "Prime Minister"),
        "JOR": CountryLeader(countryID: "JOR", name: "Abdullah II", title: "King"),
        "JPN": CountryLeader(countryID: "JPN", name: "Sanae Takaichi", title: "Prime Minister"),
        "KAZ": CountryLeader(countryID: "KAZ", name: "Kassym-Jomart Tokayev", title: "President"),
        "KEN": CountryLeader(countryID: "KEN", name: "William Ruto", title: "President"),
        "KGZ": CountryLeader(countryID: "KGZ", name: "Sadyr Japarov", title: "President"),
        "KHM": CountryLeader(countryID: "KHM", name: "Hun Manet", title: "Prime Minister"),
        "KOR": CountryLeader(countryID: "KOR", name: "Lee Jae-myung", title: "President"),
        "KOS": CountryLeader(countryID: "KOS", name: "Albin Kurti", title: "Prime Minister"),
        "KWT": CountryLeader(countryID: "KWT", name: "Meshal Al-Ahmad Al-Jaber Al-Sabah", title: "Emir"),
        "LAO": CountryLeader(countryID: "LAO", name: "Thongloun Sisoulith", title: "President"),
        "LBN": CountryLeader(countryID: "LBN", name: "Joseph Aoun", title: "President"),
        "LBR": CountryLeader(countryID: "LBR", name: "Joseph Boakai", title: "President"),
        "LBY": CountryLeader(countryID: "LBY", name: "Abdul Hamid Dbeibeh", title: "Prime Minister"),
        "LKA": CountryLeader(countryID: "LKA", name: "Anura Kumara Dissanayake", title: "President"),
        "LSO": CountryLeader(countryID: "LSO", name: "Sam Matekane", title: "Prime Minister"),
        "LTU": CountryLeader(countryID: "LTU", name: "Inga Ruginienė", title: "Prime Minister"),
        "LUX": CountryLeader(countryID: "LUX", name: "Luc Frieden", title: "Prime Minister"),
        "LVA": CountryLeader(countryID: "LVA", name: "Evika Siliņa", title: "Prime Minister"),
        "MAR": CountryLeader(countryID: "MAR", name: "Mohammed VI", title: "King"),
        "MDA": CountryLeader(countryID: "MDA", name: "Maia Sandu", title: "President"),
        "MDG": CountryLeader(countryID: "MDG", name: "Michael Randrianirina", title: "President (Transitional)"),
        "MEX": CountryLeader(countryID: "MEX", name: "Claudia Sheinbaum", title: "President"),
        "MKD": CountryLeader(countryID: "MKD", name: "Hristijan Mickoski", title: "Prime Minister"),
        "MLI": CountryLeader(countryID: "MLI", name: "Assimi Goïta", title: "President (Transitional)"),
        "MMR": CountryLeader(countryID: "MMR", name: "Min Aung Hlaing", title: "Prime Minister"),
        "MNE": CountryLeader(countryID: "MNE", name: "Milojko Spajić", title: "Prime Minister"),
        "MNG": CountryLeader(countryID: "MNG", name: "Gombojav Zandanshatar", title: "Prime Minister"),
        "MOZ": CountryLeader(countryID: "MOZ", name: "Daniel Chapo", title: "President"),
        "MRT": CountryLeader(countryID: "MRT", name: "Mohamed Ould Ghazouani", title: "President"),
        "MWI": CountryLeader(countryID: "MWI", name: "Peter Mutharika", title: "President"),
        "MYS": CountryLeader(countryID: "MYS", name: "Anwar Ibrahim", title: "Prime Minister"),
        "NAM": CountryLeader(countryID: "NAM", name: "Netumbo Nandi-Ndaitwah", title: "President"),
        "NER": CountryLeader(countryID: "NER", name: "Abdourahamane Tchiani", title: "President (Transitional)"),
        "NGA": CountryLeader(countryID: "NGA", name: "Bola Tinubu", title: "President"),
        "NIC": CountryLeader(countryID: "NIC", name: "Daniel Ortega", title: "President"),
        "NLD": CountryLeader(countryID: "NLD", name: "Rob Jetten", title: "Prime Minister"),
        "NOR": CountryLeader(countryID: "NOR", name: "Jonas Gahr Støre", title: "Prime Minister"),
        "NPL": CountryLeader(countryID: "NPL", name: "Sushila Karki", title: "Prime Minister"),
        "NZL": CountryLeader(countryID: "NZL", name: "Christopher Luxon", title: "Prime Minister"),
        "OMN": CountryLeader(countryID: "OMN", name: "Haitham bin Tariq", title: "Sultan"),
        "PAK": CountryLeader(countryID: "PAK", name: "Shehbaz Sharif", title: "Prime Minister"),
        "PAN": CountryLeader(countryID: "PAN", name: "José Raúl Mulino", title: "President"),
        "PER": CountryLeader(countryID: "PER", name: "José Jerí", title: "President"),
        "PHL": CountryLeader(countryID: "PHL", name: "Ferdinand Marcos Jr.", title: "President"),
        "PNG": CountryLeader(countryID: "PNG", name: "James Marape", title: "Prime Minister"),
        "POL": CountryLeader(countryID: "POL", name: "Donald Tusk", title: "Prime Minister"),
        "PRK": CountryLeader(countryID: "PRK", name: "Kim Jong Un", title: "Supreme Leader"),
        "PRT": CountryLeader(countryID: "PRT", name: "Luís Montenegro", title: "Prime Minister"),
        "PRY": CountryLeader(countryID: "PRY", name: "Santiago Peña", title: "President"),
        "PSX": CountryLeader(countryID: "PSX", name: "Mahmoud Abbas", title: "President"),
        "QAT": CountryLeader(countryID: "QAT", name: "Tamim bin Hamad Al Thani", title: "Emir"),
        "ROU": CountryLeader(countryID: "ROU", name: "Nicușor Dan", title: "President"),
        "RUS": CountryLeader(countryID: "RUS", name: "Vladimir Putin", title: "President"),
        "RWA": CountryLeader(countryID: "RWA", name: "Paul Kagame", title: "President"),
        "SAU": CountryLeader(countryID: "SAU", name: "Mohammed bin Salman", title: "Crown Prince and Prime Minister"),
        "SDN": CountryLeader(countryID: "SDN", name: "Abdel Fattah al-Burhan", title: "Chairman of the Sovereignty Council"),
        "SDS": CountryLeader(countryID: "SDS", name: "Salva Kiir Mayardit", title: "President"),
        "SEN": CountryLeader(countryID: "SEN", name: "Bassirou Diomaye Faye", title: "President"),
        "SLB": CountryLeader(countryID: "SLB", name: "Jeremiah Manele", title: "Prime Minister"),
        "SLE": CountryLeader(countryID: "SLE", name: "Julius Maada Bio", title: "President"),
        "SLV": CountryLeader(countryID: "SLV", name: "Nayib Bukele", title: "President"),
        "SOM": CountryLeader(countryID: "SOM", name: "Hassan Sheikh Mohamud", title: "President"),
        "SRB": CountryLeader(countryID: "SRB", name: "Aleksandar Vučić", title: "President"),
        "SUR": CountryLeader(countryID: "SUR", name: "Jennifer Geerlings-Simons", title: "President"),
        "SVK": CountryLeader(countryID: "SVK", name: "Robert Fico", title: "Prime Minister"),
        "SVN": CountryLeader(countryID: "SVN", name: "Robert Golob", title: "Prime Minister"),
        "SWE": CountryLeader(countryID: "SWE", name: "Ulf Kristersson", title: "Prime Minister"),
        "SWZ": CountryLeader(countryID: "SWZ", name: "Mswati III", title: "King"),
        "SYR": CountryLeader(countryID: "SYR", name: "Ahmed al-Sharaa", title: "President (Transitional)"),
        "TCD": CountryLeader(countryID: "TCD", name: "Mahamat Idriss Déby", title: "President"),
        "TGO": CountryLeader(countryID: "TGO", name: "Faure Gnassingbé", title: "President of the Council of Ministers"),
        "THA": CountryLeader(countryID: "THA", name: "Anutin Charnvirakul", title: "Prime Minister"),
        "TJK": CountryLeader(countryID: "TJK", name: "Emomali Rahmon", title: "President"),
        "TKM": CountryLeader(countryID: "TKM", name: "Serdar Berdimuhamedow", title: "President"),
        "TLS": CountryLeader(countryID: "TLS", name: "Xanana Gusmão", title: "Prime Minister"),
        "TTO": CountryLeader(countryID: "TTO", name: "Kamla Persad-Bissessar", title: "Prime Minister"),
        "TUN": CountryLeader(countryID: "TUN", name: "Kais Saied", title: "President"),
        "TUR": CountryLeader(countryID: "TUR", name: "Recep Tayyip Erdoğan", title: "President"),
        "TWN": CountryLeader(countryID: "TWN", name: "Lai Ching-te", title: "President"),
        "TZA": CountryLeader(countryID: "TZA", name: "Samia Suluhu Hassan", title: "President"),
        "UGA": CountryLeader(countryID: "UGA", name: "Yoweri Museveni", title: "President"),
        "UKR": CountryLeader(countryID: "UKR", name: "Volodymyr Zelenskyy", title: "President"),
        "URY": CountryLeader(countryID: "URY", name: "Yamandú Orsi", title: "President"),
        "USA": CountryLeader(countryID: "USA", name: "Donald Trump", title: "President"),
        "UZB": CountryLeader(countryID: "UZB", name: "Shavkat Mirziyoyev", title: "President"),
        "VEN": CountryLeader(countryID: "VEN", name: "Nicolás Maduro", title: "President"),
        "VNM": CountryLeader(countryID: "VNM", name: "Tô Lâm", title: "General Secretary"),
        "VUT": CountryLeader(countryID: "VUT", name: "Jotham Napat", title: "Prime Minister"),
        "YEM": CountryLeader(countryID: "YEM", name: "Rashad al-Alimi", title: "Chairman of the Presidential Leadership Council"),
        "ZAF": CountryLeader(countryID: "ZAF", name: "Cyril Ramaphosa", title: "President"),
        "ZMB": CountryLeader(countryID: "ZMB", name: "Hakainde Hichilema", title: "President"),
        "ZWE": CountryLeader(countryID: "ZWE", name: "Emmerson Mnangagwa", title: "President"),
    ]

    /// The curated leader on record for a country, if any.
    static func leader(forCountryID id: String) -> CountryLeader? {
        leadersByCountryID[id]
    }
}
