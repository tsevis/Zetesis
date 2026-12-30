import Foundation

/// What tells the country of a publisher: the first figures of its ISBNs, and the towns publishers are in.
/// Countries go by their two letters (ISO 3166).
enum PlacesOfPrint {
    /// The countries an ISBN's group stands for, the likeliest first. Groups 0 and 1 are all who publish in English.
    static func countries(ofGroup isbn: String) -> [String] {
        if let country = beyond978.first(where: { isbn.hasPrefix($0.key) })?.value { return [country] }
        guard isbn.hasPrefix("978") else { return [] }
        let number = isbn.dropFirst(3)
        switch number.first {
        case "0", "1": return english
        case "2": return ["FR", "CH", "BE", "CA", "LU"]
        case "3": return ["DE", "CH", "AT"]
        case "4": return ["JP"]
        case "5": return ["RU"]
        case "7": return ["CN"]
        default: return [4, 3, 2].lazy.compactMap { groups[String(number.prefix($0))] }.first.map { [$0] } ?? []
        }
    }

    static let english = ["US", "GB", "CA", "AU", "IE", "NZ", "ZA"]

    /// Of a publisher in English, by the figures after 978.
    static func publisher(of isbn: String) -> String? {
        guard isbn.hasPrefix("978") else { return nil }
        let number = isbn.dropFirst(3)
        return (3...7).reversed().lazy.compactMap { publishers[String(number.prefix($0))] }.first
    }

    private static let beyond978 = ["97910": "FR", "97911": "KR", "97912": "IT", "9798": "US"]

    private static let groups = table("""
        CZ 80 | IN 81 93 | NO 82 | PL 83 | ES 84 | BR 65 85 | RS 86 | DK 87 | IT 88 | KR 89 | NL 90 94 | SE 91 | IR 600 622 964 | KZ 601 9965
        ID 602 623 979 | SA 603 9960 | VN 604 | TR 605 625 975 9944 | RO 606 630 973 | MX 607 968 970 | MK 608 | LT 609 9955 9986 | TH 611 616 974
        PE 612 9972 | LB 614 9953 | HU 615 963 | UA 617 966 | GR 618 960 | BG 619 954 | PH 621 971 | AR 631 950 987 | FI 951 952 | HR 953
        LK 955 | CL 956 | TW 957 986 626 | CO 958 628 | CU 959 | SI 961 | HK 962 988 | IL 965 | MY 967 983 | PK 969 | PT 972 989 | EG 977 | NG 978
        VE 980 | SG 981 | BD 984 | BY 985 | AM 9939 | GE 9941 | EE 9949 9985 | JO 9957 | CY 9963 | MA 9954 9981 | TN 9973 | AE 9948 | IS 9979 9935
        LV 9984 9934 | UY 9974 | EC 9978 9942
        """)

    private static let publishers = table("""
        US 0486 0262 0691 0300 0226 0520 0231 0674 0801 0816 0822 0471 1118 1119 0764 0470 0847 0810 1419 0823 0811 1452 1568 1616 1564 1592 1631 1600 1610
        US 0871 0295 0805 08027 0060 0061 0062 0316 0385 0394 0375 0307 0393 0671 0684 0743 1416 1451 0312 0374 0321 0201 0133 0131 0132 0130 0070 0071 1259 0596 1491 1449 1098 0387 1441 1461 1493
        US 0123 0121 0120 0756 0804 0892 1606 0870 1588 1633 0670 0399 0440 0553 0345 0679 0812 0151 0156 0395 0618 0544 0807 0891 1581 1621 0442 0895 0716 0534 0495 1337
        US 0890 0898 1560 1568 1580 1589 1609 1620 1440 1599 1890 1933 1934 1935 1938 1940 1942 1944 1950 0764 0887 0914 0916 0933 0937 0942 0943 0945 0962 0963 0964 0965 0966 0967 0970 0971 0972 0974 0975 0976 0977 0978 0979 0980 0982 0983 0984 0985 0986 0988 0989 0990 0991 0692 0615 1300 1312 1453 1456 1463 1466 1475 1477 1478 1479 1480 1481 1482 1483 1484 1490 1492 1494 1495 1496 1497 1499 1500 1501 1502 1503 1505 1507 1508 1511 1512 1514 1515 1516 1517 1518 1519 1522 1523 1530 1532 1533 1534 1535 1536 1537 1539 1540 1541 1542 1543 1544 1545 1546 1547 1548 1549 1550
        GB 0500 1003 1041 0429 0080 0714 0198 0199 0192 0521 1107 1108 1316 0415 1138 1315 0203 0367 1856 1780 1786 1447 1846 1852 0713 1849 1474 1472 1350 1847 1845 1859 0141 0140 0099 0571 0330 0333 0230 1403 1137 0719 0748 0754 1409 0853 1848 0750 0240 0905 0906 0907 0946 0948 0951 0952 0953 0955 0956 0957 0992 0993 0995 1405 1408 1851 1854 1857 1858 1860 1861 1862 1870 1872 1873 1874 1898 1899 1900 1901 1902 1903 1904 1905 1906 1907 1908 1909 1910 1911 1912 1913 1914 1782 1783 1784 1785 1787 1788 1789 1781 0349 0224 0297 0304 0340 0434 0435 0436 0563 0575 0600 0701 0718 0747 0749 0752 0855 0856 0857 0859 0900 0901 0902 0903 0904
        AU 0642 0724 0732 0733 0855 1740 1741 1742 1743 1760 1863 1864 1865 1875 1876 1877 1920 1921 1922 1925 | CA 0773 0774 08020 0887 0888 0889 0919 0920 0921 1442 1487 1550 1551 1552 1553 1554 1770 1771 1772 1894 1895 1896 1897 1926 1927 1928 1988 1989 1990
        """)

    /// Towns with publishers, as title pages write them, without accents. Towns that are also common words are left out.
    static let towns = table("""
        US New_York|Chicago|Boston|San_Francisco|Los_Angeles|Philadelphia|Berkeley|Princeton|New_Haven|Brooklyn|Garden_City|Englewood_Cliffs|Hoboken|Mineola|Cincinnati|Washington,_D.C.|Washington_DC|Seattle|Minneapolis|Baltimore|Sebastopol|Indianapolis|Upper_Saddle_River|Cambridge,_Mass|Cambridge,_MA|Cambridge_MA|Cambridge,_Massachusetts|Gloucester,_Mass|Beverly,_Mass|Beverly,_MA|Reading,_Mass|Reading,_MA|Peoria|Springfield,_Mass|Pasadena|Austin,_Texas|Ithaca|Atglen|Loveland,_Colorado|Lafayette,_CA|Santa_Monica|Santa_Barbara|Milwaukee|Detroit|Pittsburgh|St._Louis|Redwood_City|Stanford,_California|Boca_Raton|Rutland,_Vermont|Honolulu|Scranton|Worcester,_Mass|Buffalo,_N
        GB London|Oxford|Edinburgh|Glasgow|Cambridge_University_Press|Manchester|Birmingham|Aldershot|Harmondsworth|Tunbridge_Wells|Abingdon|Basingstoke|Leicester|Liverpool|Londini
        FR Paris|Lyon|Marseille|Strasbourg|Toulouse|Mulhouse|Montpellier|Rouen|Parisiis|Bordeaux|Dornach|Arles
        DE Berlin|Leipzig|Munchen|Munich|Koln|Cologne|Stuttgart|Frankfurt|Hamburg|Dresden|Nurnberg|Nuremberg|Heidelberg|Mainz|Darmstadt|Hannover|Augsburg|Weimar|Plauen|Dusseldorf|Ravensburg|Wiesbaden|Tubingen|Gottingen|Braunschweig|Karlsruhe|Bielefeld
        AT Wien|Vienna|Salzburg|Graz|Innsbruck | CH Basel|Zurich|Geneve|Geneva|Lausanne|Bern|Sankt_Gallen|St._Gallen|Baden,_Switzerland|Sulgen|Teufen
        IT Milano|Milan|Roma|Torino|Turin|Firenze|Florence|Venezia|Venetia|Bologna|Napoli|Bergamo|Modena|Mantova|Padova|Siena|Bari|Palermo|Genova|Ravenna|Perugia
        NL Amsterdam|Rotterdam|Den_Haag|The_Hague|'s-Gravenhage|Leiden|Utrecht|Haarlem|Eindhoven|Arnhem|Dordrecht | BE Bruxelles|Brussels|Brussel|Antwerpen|Antwerp|Anvers|Gent|Leuven|Louvain|Turnhout|Liege
        ES Madrid|Barcelona|Sevilla|Granada|Bilbao | PT Lisboa|Lisbon|Coimbra | DK Copenhagen|Kobenhavn|Aarhus | SE Stockholm|Goteborg|Uppsala | NO Oslo|Kristiania|Bergen | FI Helsinki
        PL Warszawa|Warsaw|Krakow|Wroclaw | CZ Praha|Prague|Brno | HU Budapest | RO Bucuresti|Bucharest | GR Athens|Athenai|Αθηνα|ΑΘΗΝΑ|Αθηναι|Θεσσαλονικη | TR Istanbul|Ankara|Izmir | CY Nicosia|Λευκωσια
        RU Москва|Moscow|Ленинград|Leningrad|Санкт-Петербург|St._Petersburg|С.-Петербургъ | UA Київ|КИІВ|КИЇВ|Киіў|Киів|Киев|Kiev|Kyiv|Львів|Львов|Lviv|Харків|Kharkiv|Одеса
        JP Tokyo|Kyoto|Osaka|東京|京都|大阪 | CN Beijing|Peking|Shanghai|北京|上海|南京|天津|广州|杭州|长沙|重庆|沈阳|武汉|成都 | HK Hong_Kong|香港 | TW Taipei|台北|臺北 | KR Seoul|서울 | SG Singapore
        IN New_Delhi|Delhi|Bombay|Mumbai|Calcutta|Madras|Chennai|Bangalore|Ahmedabad | IR Tehran|Teheran|تهران | EG Cairo|القاهرة | LB Beirut|بيروت | PK Karachi|Lahore|کراچی|لاہور | IL Jerusalem|Tel_Aviv
        CA Toronto|Montreal|Ottawa|Vancouver | AU Sydney|Melbourne|Canberra | IE Dublin | MX Mexico_City|Mexico,_D.F. | AR Buenos_Aires | BR Sao_Paulo|Rio_de_Janeiro | ZA Cape_Town|Johannesburg
        """, among: "|", isTowns: true)

    /// "US 0486 0262 | GB 0500" as 0486: US, 0262: US, 0500: GB. The towns of a country are parted by bars, words by "_".
    private static func table(_ text: String, among: Character = " ", isTowns: Bool = false) -> [String: String] {
        let countries = text.split(separator: "\n").flatMap { $0.split(separator: /\s\|\s/) }
        return countries.reduce(into: [:]) { table, line in
            let words = line.split(separator: " ", maxSplits: 1)
            guard words.count == 2 else { return }
            for name in words[1].split(separator: among) {
                let name = isTowns ? name.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces) : String(name)
                if table[name] == nil { table[name] = String(words[0]) }
            }
        }
    }
}
