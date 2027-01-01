"""The men's names: writes first_names and last_names of both sides into data/factions.json.
One word each (the game takes the last word for the surname). Common names of men born about 1900-1923;
the Red Army's come from all over the Union, about seven in ten Russian. Edit here, then: python tools/soldier_names.py"""
import json, re, pathlib

DE_FIRST = """Hans Karl Wilhelm Friedrich Otto Heinrich Ernst Walter Josef Paul Kurt Werner Helmut Gerhard Fritz Hermann Willi Rudolf
Alfred Erich Georg Johann Franz Herbert Max Bruno Richard Robert Albert Emil Gustav August Ludwig Anton Alois Konrad Martin Peter
Heinz Günter Horst Rolf Egon Erwin Arthur Oskar Hugo Theodor Eduard Felix Leo Siegfried Lothar Manfred Joachim Jürgen Klaus Dieter
Wolfgang Ulrich Bernhard Clemens Johannes Jakob Matthias Michael Andreas Stefan Viktor Waldemar Arnold Artur Eugen Ferdinand Gottfried
Leopold Reinhold Reinhard Rupert Sebastian Simon Thomas Valentin Xaver Adolf Armin Benno Christian Edgar Edmund Ewald Gerd Günther
Harald Hubert Ignaz Julius Kaspar Korbinian Kuno Lorenz Ottokar Philipp Raimund Roland Severin Theo Traugott Wendelin Wenzel Wilfried Winfried
Engelbert Erhard Guido Hartmut Helmuth Hinrich Jochen Norbert Oswald Siegmund""".split()
DE_LAST = """Becker Schmidt Fischer Weber Wagner Hoffmann Schulz Koch Richter Klein Wolf Neumann Braun Krueger Hartmann Müller Meyer Schneider
Bauer Schäfer Schröder Zimmermann Hofmann Schmitz Krause Lange Schmitt Werner Krause Meier Lehmann Schmid Schulze Maier Köhler Herrmann König
Walter Mayer Huber Kaiser Fuchs Peters Lang Scholz Möller Weiß Jung Hahn Schubert Vogel Friedrich Keller Günther Frank Berger Winkler
Roth Beck Lorenz Baumann Franke Albrecht Schuster Simon Ludwig Böhm Winter Kraus Martin Schumacher Krämer Vogt Stein Jäger Otto Sommer
Groß Seidel Heinrich Brandt Haas Schreiber Graf Schulte Dietrich Ziegler Kuhn Kühn Pohl Engel Horn Busch Bergmann Thomas Voigt Sauer
Arnold Wolff Pfeiffer Ernst Lindner Hübner Kramer Lindemann Franz Hansen Petersen Jansen Claasen Harms Behrens Lüders Thiessen Martens
Nowak Kowalski Kaminski Wieczorek Zielinski Sobotta Kaczmarek Gruber Steiner Moser Pichler Egger Wimmer Auer Brunner Reiter Lechner Hofer
Ebner Aigner Haider Wallner Zauner Obermaier Niedermeier Stadler Kirchner Kern Ott Hein Heinze Förster Ritter Fiedler Nagel Reuter Götz
Henkel Ebert Thiele Kunze Barth Seifert Marx Hesse Bender Böttcher Bachmann Blum Bock Brinkmann Buchholz Burger Conrad Dorn Eckert Ehlers
Fleischer Freund Fritsch Geiger Gerlach Glaser Göbel Grimm Hagen Hammer Heller Hinz Hirsch Hummel Jahn Kessler Kirsch Köster Kolb Korn
Kröger Kruse Langer Lemke Linke Lohmann Mertens Merz Mohr Naumann Nickel Noack Paul Pieper Preuss Rademacher Rau Reimann Rieger Riedel
Rohde Rudolph Ruppert Sander Schade Schenk Schilling Schindler Schlüter Schütte Schwarz Seitz Springer Stark Stolz Strauß Thiel Trautmann
Ulrich Unger Urban Voss Wegner Weidner Wendt Wenzel Wirth Witt Wilke Wulf Zander Zeller Kretschmer Radtke Pagel Teschner Wiesner Dombrowski
Falkner Hauser Kellner Lutz Reinhardt Stahl Steinbach Tietz Uhlig Vetter Zeidler Zöllner Rehm Bischoff Bruns Dreyer Eggers Feldmann Gebhardt""".split()
RU_FIRST = """Ivan Pyotr Nikolai Aleksei Sergei Mikhail Vasily Dmitri Grigori Fyodor Andrei Yakov Pavel Boris Semyon Aleksandr Vladimir Viktor
Konstantin Georgi Yegor Stepan Ilya Anatoly Yevgeni Leonid Gennadi Valentin Kuzma Matvei Timofei Trofim Zakhar Yefim Nikita Maksim Roman
Anton Afanasi Arkhip Arseni Averyan Vikenti Vitaly Vlas Vsevolod Gavriil Gerasim Gleb Danila Demyan Denis Yelisei Yemelyan Yermolai Zinovi
Ignat Innokenti Iosif Kirill Klim Kondrat Kornei Lavrenti Lev Luka Lukyan Makar Mark Miron Mitrofan Naum Nazar Nikifor Oleg Osip Pakhom
Panteleimon Platon Prokhor Prokofi Rodion Savva Savely Sidor Spiridon Taras Terenti Tikhon Ustin Filipp Foma Khariton Yuri Yulian Artyom
Bogdan Ostap Panas Mykola Petro Vasyl Hryhory Oleksa Yanka Ales Mikola Rustam Rashid Akhmed Ibrahim Timur Marat Shamil Kasym Nurlan Baurzhan
Tolegen Aman Vakhtang Shota Givi Irakli Tigran Ashot Gevorg Suren Aram Ali Gasan Mamed Alisher Usman Karim""".split()
RU_LAST = """Ivanov Petrov Smirnov Kuznetsov Popov Sokolov Lebedev Kozlov Novikov Morozov Volkov Zaitsev Orlov Fedorov Belov Vasiliev Mikhailov
Solovyov Pavlov Semyonov Golubev Vinogradov Bogdanov Vorobyov Nikitin Zakharov Borisov Korolyov Gerasimov Ponomaryov Grigoriev Lazarev
Medvedev Yershov Sobolev Ryabov Polyakov Tsvetkov Danilov Zhukov Frolov Zhuravlyov Nikolaev Krylov Maksimov Sidorov Osipov Belousov Fedotov
Dorofeev Yegorov Matveev Bobrov Dmitriev Kalinin Anisimov Petukhov Antonov Timofeev Nikiforov Veselov Filippov Markov Bolshakov Sukhanov
Mironov Shiryaev Aleksandrov Konovalov Shestakov Kazakov Yefimov Denisov Gromov Fomin Davydov Melnikov Shcherbakov Blinov Kolesnikov Karpov
Afanasiev Vlasov Maslov Isakov Tikhonov Aksyonov Gavrilov Rodionov Kotov Gorbunov Kudryashov Bykov Zuev Tretyakov Savelyev Panov Rybakov
Suvorov Abramov Voronov Mukhin Arkhipov Trofimov Martynov Yemelyanov Gorshkov Chernov Ovchinnikov Seleznyov Panfilov Kopylov Mikheev Galkin
Nazarov Lobanov Lukin Belyakov Potapov Nekrasov Khokhlov Zhdanov Naumov Shilov Vorontsov Yermakov Drozdov Ignatyev Savin Loginov Safonov
Kapustin Kirillov Moiseev Yeliseev Koshelev Kostin Gorbachyov Orekhov Yefremov Isaev Yevdokimov Kalashnikov Kabanov Noskov Yudin Kulagin
Lapin Prokhorov Nesterov Kharitonov Agafonov Muravyov Larionov Fedoseev Zimin Pakhomov Shubin Ignatov Filatov Kryukov Rogov Kulakov Terentyev
Molchanov Vladimirov Artemyev Guryev Zinovyev Grishin Kononov Dementyev Sitnikov Simonov Mishin Fadeev Komissarov Mamontov Nosov Gulyaev
Sharov Ustinov Vishnyakov Yevseev Lavrentyev Bragin Konstantinov Kornilov Avdeev Zykov Biryukov Sharapov Nikonov Shchukin Dyachkov Odintsov
Sazonov Yakushev Krasilnikov Gordeev Samoilov Knyazev Bespalov Uvarov Shashkov Bobylyov Doronin Belozyorov Rozhkov Samsonov Myasnikov Likhachyov
Burov Sysoev Fomichyov Rusakov Strelkov Gushchin Teterin Kolobov Subbotin Fokin Blokhin Seliverstov Pestov Kondratyev Silin Merkushev Lytkin
Shevchenko Kovalenko Bondarenko Tkachenko Kravchenko Oliynyk Shevchuk Koval Polishchuk Bondar Boyko Marchenko Lysenko Moroz Savchenko Rudenko
Petrenko Klymenko Pavlenko Sydorenko Kharchenko Hrytsenko Romanenko Zinchenko Ponomarenko Onishchenko Panchenko Yurchenko Khomenko Litvinenko
Kovalchuk Kravets Melnyk Hordiyenko Taranenko Zhuk Novik Kozlovsky Zaretsky Dubrovsky Karpovich Yankovsky Adamovich Lukashevich Stankevich
Bogdanovich Savitsky Sinitsky Radkevich Kupriyanov Gareev Khabibullin Valeev Akhmetov Galiev Sadykov Safin Nurgaliev Yusupov Rakhimov
Karimov Ismailov Aliev Mamedov Guseinov Suleimanov Omarov Zhumabaev Tuleev Kasymov Bekov Abdullin Beridze Kapanadze Gelashvili Lomidze
Maisuradze Tsereteli Petrosyan Sarkisyan Grigoryan Arutyunyan Akopyan Khachatryan""".split()


def once(a):
    return list(dict.fromkeys(a))


if __name__ == "__main__":
    p = pathlib.Path(__file__).parents[1] / "data/factions.json"
    raw = p.read_bytes().decode("utf8")
    nl = "\r\n" if "\r\n" in raw else "\n"
    d = json.loads(raw)
    for side, first, last in [("germany", DE_FIRST, DE_LAST), ("soviet", RU_FIRST, RU_LAST)]:
        at = raw.index('"%s"' % side)
        for key, names in [("first_names", once(first)), ("last_names", once(last))]:
            i = raw.index('"%s"' % key, at)
            j = raw.index("]", i)
            rows = [names[k:k + 12] for k in range(0, len(names), 12)]
            body = ("," + nl).join("      " + ", ".join(json.dumps(n, ensure_ascii=False) for n in r) for r in rows)
            raw = raw[:i] + '"%s": [' % key + nl + body + nl + "    " + raw[j:]
            print(side, key, len(names))
    new = json.loads(raw)
    for s in ("germany", "soviet"):
        for k in d[s]:
            assert k in ("first_names", "last_names") or d[s][k] == new[s][k]
    p.write_bytes(raw.encode("utf8"))
