"""Soldiers' voices: the script the men speak, and the cutter that turns long takes into game clips.

The takes are generated with ElevenLabs (eleven_v4), one passage per man and mood, then cut here:
    python tools/voice_lines.py --prompt de a combat     # the text of one passage
    python tools/voice_lines.py --cut FOLDER [de|ru]     # FOLDER/de_a_combat.mp3 ... -> assets/audio/voices/
A line is (event, words). Lines of one event differ from man to man, so nobody repeats another.
"""
import re, sys, os, subprocess, difflib

CAST = {
    "de": {"a": "2F0dLTNYUsy6nI0K85EJ", "b": "Z2yQ1EdlDmcIgh9Pn4Lw", "c": "FFxOzjvwsscARJlhbn9n"},
    "ru": {"a": "QCiPiWANTsij5BJhlGio", "b": "1N8eLao9qEQnSQk4V28c", "c": "JGgwrjLxIJIJmHRAjdVN"},
}
TAG = {"calm": "[firm, loud soldier's voice]", "combat": "[shouting desperately]"}

S = {}
S["de", "a", "calm"] = [
    ("select", "Zur Stelle, Herr Leutnant!"), ("select", "Erwarte Ihre Befehle!"),
    ("move", "Verstanden, wir rücken vor!"), ("move", "Los, Männer, vorwärts!"),
    ("hold", "Wir halten die Stellung!"), ("dig", "Spaten raus, eingraben!")]
S["de", "a", "combat"] = [
    ("select_fire", "Wir liegen unter Feuer! Befehle?"), ("attack", "Angriff! Mir nach!"),
    ("contact", "Feind voraus!"), ("contact", "Da drüben, Russen!"), ("tank", "Panzer! Feindlicher Panzer!"),
    ("reload", "Ich lade nach!"), ("cover", "Ich gebe dir Deckung!"),
    ("grenade_in", "Granate! In Deckung!"), ("grenade_out", "Handgranate, Achtung!"),
    ("medic", "Sanitäter! Ich bin getroffen!"), ("medic_answer", "Halt durch, Kamerad!"),
    ("casualty", "Mann verwundet!"), ("fear", "Die sind überall!"), ("fear", "Wir gehen hier alle drauf!"),
    ("steady", "Ruhig bleiben! Weiterfeuern!"), ("steady", "Reißt euch zusammen!"),
    ("order", "Feuer frei!"), ("order", "Köpfe runter!"), ("hit", "Den hab ich erwischt!"),
    ("low_ammo", "Ich habe kaum noch Munition!"), ("ammo_answer", "Spar dir die Kugeln!"),
    ("retreat", "Zurück! Alle zurück!"), ("panic", "Weg hier! Bloß weg hier!"),
    ("surrender", "Nicht schießen! Nicht schießen!"), ("victory", "Wir haben es geschafft!"),
    ("pain", "Aaah! Mein Bein! Mein Bein!")]
S["de", "b", "calm"] = [
    ("select", "Jawohl, Herr Leutnant?"), ("select", "Wir sind bereit!"),
    ("move", "Zu Befehl! Wir gehen los!"), ("move", "Bewegung, Bewegung!"),
    ("hold", "Hier bleiben wir!"), ("dig", "Na los, wir graben uns ein!")]
S["de", "b", "combat"] = [
    ("select_fire", "Herr Leutnant, was sollen wir tun?"), ("attack", "Vorwärts! Zum Angriff!"),
    ("contact", "Ich sehe sie! Da vorne!"), ("contact", "Feindliche Infanterie!"), ("tank", "Achtung, Panzer!"),
    ("reload", "Muss nachladen! Deckt mich!"), ("reload", "Magazin leer!"), ("cover", "Lade nach, ich halte sie auf!"),
    ("grenade_in", "Vorsicht, Handgranate!"), ("grenade_out", "Granate fliegt!"),
    ("medic", "Hilfe! Ich brauche einen Sani!"), ("medic_answer", "Ich komme! Bleib liegen!"),
    ("casualty", "Es hat einen erwischt!"), ("fear", "Ich will hier nicht sterben!"), ("fear", "Wo kommt das her?"),
    ("steady", "Kopf unten lassen, Junge!"), ("steady", "Wir schaffen das! Haltet durch!"),
    ("order", "Schießt weiter! Nicht aufhören!"), ("order", "In Deckung bleiben!"), ("hit", "Einer weniger!"),
    ("low_ammo", "Munition! Ich brauche Munition!"), ("ammo_answer", "Ich habe selber nichts mehr!"),
    ("retreat", "Rückzug! Rückzug!"), ("panic", "Lauft! Lauft um euer Leben!"),
    ("surrender", "Ich ergebe mich!"), ("pain", "Aaah! Mich hat's erwischt!")]
S["de", "c", "calm"] = [
    ("select", "Ja, Herr Leutnant?"), ("select", "Wir warten auf Befehle."),
    ("move", "Alles klar, wir sind unterwegs!"), ("move", "Mir nach, zügig!"),
    ("hold", "Stellung wird gehalten!"), ("dig", "Schützenloch wird ausgehoben!")]
S["de", "c", "combat"] = [
    ("select_fire", "Wir stecken fest! Was jetzt?"), ("attack", "Auf sie! Los!"),
    ("contact", "Feindkontakt!"), ("contact", "Achtung, da bewegt sich was!"), ("tank", "Da kommt ein Panzer!"),
    ("reload", "Nachladen!"), ("reload", "Bin leer, Moment!"), ("cover", "Alles klar, ich decke dich!"),
    ("grenade_in", "Granate! Weg da!"), ("grenade_out", "Handgranate raus!"),
    ("medic", "Helft mir! Bitte, helft mir!"), ("medic_answer", "Ich bin gleich bei dir!"),
    ("casualty", "Oh Gott, er ist tot!"), ("fear", "Ich kann nicht mehr!"), ("fear", "Die schießen uns zusammen!"),
    ("steady", "Bleib bei mir! Schieß weiter!"), ("steady", "Nur die Ruhe, zielen, dann schießen!"),
    ("order", "Haltet sie unten!"), ("order", "Nicht stehen bleiben!"), ("hit", "Treffer! Er liegt!"),
    ("low_ammo", "Letztes Magazin!"), ("ammo_answer", "Dann mach jeden Schuss wert!"),
    ("retreat", "Wir müssen zurück!"), ("panic", "Das ist Wahnsinn! Ich haue ab!"),
    ("surrender", "Bitte nicht! Ich gebe auf!"), ("pain", "Aaah! Mein Arm!")]
S["ru", "a", "calm"] = [
    ("select", "Слушаю, товарищ командир!"), ("select", "Ждём ваших приказов!"),
    ("move", "Есть! Выдвигаемся!"), ("move", "За мной, бойцы!"),
    ("hold", "Держим позицию!"), ("dig", "Лопаты в руки, окапываемся!")]
S["ru", "a", "combat"] = [
    ("select_fire", "Мы под огнём! Какой приказ?"), ("attack", "В атаку! За Родину!"),
    ("contact", "Вижу немцев!"), ("contact", "Противник впереди!"), ("tank", "Танк! Немецкий танк!"),
    ("reload", "Перезаряжаю!"), ("cover", "Давай, я прикрою!"),
    ("grenade_in", "Граната! Ложись!"), ("grenade_out", "Бросаю гранату!"),
    ("medic", "Санитар! Я ранен!"), ("medic_answer", "Держись, браток!"),
    ("casualty", "Нашего ранило!"), ("fear", "Они повсюду!"), ("fear", "Нас тут всех положат!"),
    ("steady", "Спокойно! Продолжать огонь!"), ("steady", "Не робей, ребята!"),
    ("order", "Огонь по врагу!"), ("order", "Не высовываться!"), ("hit", "Есть! Попал!"),
    ("low_ammo", "Патроны кончаются!"), ("ammo_answer", "Береги патроны!"),
    ("retreat", "Отходим! Все назад!"), ("panic", "Бежим! Бежим отсюда!"),
    ("surrender", "Не стреляйте! Не стреляйте!"), ("victory", "Победа! Наша взяла!"),
    ("bail", "Горим! Все из машины!"), ("pain", "Ааа! Нога! Моя нога!")]
S["ru", "b", "calm"] = [
    ("select", "Я, товарищ командир!"), ("select", "Готовы выполнять!"),
    ("move", "Так точно, идём!"), ("move", "Пошли, пошли, ребята!"),
    ("hold", "Стоим здесь!"), ("dig", "Копаем, братцы, копаем!")]
S["ru", "b", "combat"] = [
    ("select_fire", "Командир, что делать?"), ("attack", "Ура! Вперёд!"),
    ("contact", "Вон они! Прямо!"), ("contact", "Немцы! Там немцы!"), ("tank", "Танки! Танки идут!"),
    ("reload", "Заряжаю! Прикройте!"), ("reload", "Пусто! Сейчас!"), ("cover", "Заряжай, я их держу!"),
    ("grenade_in", "Берегись, граната!"), ("grenade_out", "Лови, фриц!"),
    ("medic", "Помогите! Меня зацепило!"), ("medic_answer", "Лежи, я иду к тебе!"),
    ("casualty", "Ваньку убили!"), ("fear", "Я не хочу умирать!"), ("fear", "Откуда стреляют?"),
    ("steady", "Голову ниже, парень!"), ("steady", "Держитесь, братцы!"),
    ("order", "Стреляй, не останавливайся!"), ("order", "Всем в укрытие!"), ("hit", "Одним меньше!"),
    ("low_ammo", "Дайте патронов!"), ("ammo_answer", "У меня у самого пусто!"),
    ("retreat", "Назад! Отступаем!"), ("panic", "Спасайся, кто может!"),
    ("surrender", "Сдаюсь! Я сдаюсь!"), ("pain", "Ааа! Меня ранили!")]
S["ru", "c", "calm"] = [
    ("select", "Да, товарищ командир?"), ("select", "Отделение готово."),
    ("move", "Понял, выполняем!"), ("move", "Вперёд, не отставать!"),
    ("hold", "Ни шагу назад!"), ("dig", "Роем окоп!")]
S["ru", "c", "combat"] = [
    ("select_fire", "Нас прижали! Что дальше?"), ("attack", "Вперёд! Бей их!"),
    ("contact", "Вижу противника!"), ("contact", "Смотри, там движение!"), ("tank", "Внимание, танк!"),
    ("reload", "Меняю магазин!"), ("reload", "Мне надо зарядить!"), ("cover", "Понял, прикрываю!"),
    ("grenade_in", "Граната! В сторону!"), ("grenade_out", "Граната пошла!"),
    ("medic", "Братцы, помогите!"), ("medic_answer", "Потерпи, я рядом!"),
    ("casualty", "Он убит! Он убит!"), ("fear", "Я больше не могу!"), ("fear", "Нас сейчас накроют!"),
    ("steady", "Без паники! Целься и стреляй!"), ("steady", "Рядом держись, не бойся!"),
    ("order", "Прижмите их огнём!"), ("order", "Не стоять на месте!"), ("hit", "Готов! Лежит!"),
    ("low_ammo", "Последняя обойма!"), ("ammo_answer", "Бей только наверняка!"),
    ("retreat", "Надо отходить!"), ("panic", "Всё, конец нам! Бежим!"),
    ("surrender", "Не надо! Сдаюсь!"), ("pain", "Ааа! Рука!")]


def prompt(k):
    return TAG[k[2]] + " " + "\n\n".join(t for _, t in S[k])


def words(t):
    return re.sub(r"[^\w ]", "", t.lower().replace("ё", "е").replace("-", " ")).split()


def load(path):
    import numpy as np
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", "44100", "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).copy()


def spans(k, path, x, model):
    """Where each line starts and ends, found by listening to the take and lining it up with the script."""
    import numpy as np
    heard = []
    for seg in model.transcribe(path, language=k[0], word_timestamps=True, condition_on_previous_text=False)[0]:
        for w in seg.words:
            for t in words(w.word):
                heard.append((t, w.start, w.end))
    want = [(t, i) for i, (_, line) in enumerate(S[k]) for t in words(line)]
    # Letter by letter, so a word heard slightly wrong still finds its place.
    a = [(c, i) for t, i in want for c in t]
    b = [(c, j) for j, (t, _, _) in enumerate(heard) for c in t]
    first, last, hits = {}, {}, {}
    sm = difflib.SequenceMatcher(None, [c for c, _ in a], [c for c, _ in b], False)
    for m in sm.get_matching_blocks():
        for n in range(m.size):
            i, j = a[m.a + n][1], b[m.b + n][1]
            first.setdefault(i, heard[j][1])
            last[i] = heard[j][2]
            hits[i] = hits.get(i, 0) + 1
    size = {}
    for _, i in a:
        size[i] = size.get(i, 0) + 1
    h = 441
    e = np.array([np.sqrt(np.mean(x[i:i + h] ** 2)) for i in range(0, len(x) - h, h)])
    e = np.convolve(e, np.ones(5) / 5, "same")
    n = len(S[k])
    cuts = [0.0]
    for i in range(n - 1):
        lo, hi = last.get(i), first.get(i + 1)
        if lo is None or hi is None:
            cuts.append(None)
            continue
        lo, hi = min(lo, hi) - 0.12, max(lo, hi) + 0.10
        p, q = int(lo * 100), max(int(hi * 100), int(lo * 100) + 2)
        cuts.append((p + int(np.argmin(e[p:q]))) / 100.0)
    cuts.append(len(x) / 44100.0)
    return cuts, [hits.get(i, 0) / size[i] for i in range(n)]


def finish(y, combat):
    """One clip: no rumble, no silence around it, a throat pushed hard, and every clip equally loud."""
    import numpy as np
    y = np.pad(y.astype(np.float64), 2000)
    f = np.fft.rfftfreq(len(y), 1 / 44100.0) + 1e-9
    # Presence, where consonants live: that is what gets through rifle fire.
    gain = (1 / np.sqrt(1 + (130.0 / f) ** 4)) * (1 + 0.6 * np.exp(-(np.log2(f / 2700.0) / 0.75) ** 2))
    y = np.fft.irfft(np.fft.rfft(y) * gain, len(y))
    env = np.convolve(np.abs(y), np.ones(882) / 882, "same")
    on = np.where(env > env.max() * 0.045)[0]
    y = y[max(0, on[0] - 700):on[-1] + 2600]
    loud = np.sqrt(np.mean(y[np.abs(y) > np.abs(y).max() * 0.05] ** 2))
    y = np.tanh(y / loud * (0.34 if combat else 0.30)) * 0.92
    f = min(220, len(y) // 4)
    y[:f] *= np.linspace(0, 1, f)
    f = min(2200, len(y) // 4)
    y[-f:] *= np.linspace(1, 0, f)
    return y.astype(np.float32)


def cut(folder, only=""):
    from faster_whisper import WhisperModel
    import soundfile
    model = WhisperModel("medium", device="cpu", compute_type="int8", local_files_only=True)
    root = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio", "voices")
    doubt = 0
    for k in S:
        if only not in ("", k[0]):
            continue
        path = os.path.join(folder, "_".join(k) + ".mp3")
        if not os.path.exists(path):
            print("no take for", k)
            continue
        x = load(path)
        cuts, match = spans(k, path, x, model)
        out = os.path.join(root, k[0], k[1])
        os.makedirs(out, exist_ok=True)
        count = {}
        for i, (event, line) in enumerate(S[k]):
            count[event] = count.get(event, 0) + 1
            if cuts[i] is None or cuts[i + 1] is None or match[i] < 0.6 or cuts[i + 1] - cuts[i] < 0.3:
                print("  left out", k, event, line, round(match[i], 2), cuts[i], cuts[i + 1])
                doubt += 1
                continue
            y = finish(x[int(cuts[i] * 44100):int(cuts[i + 1] * 44100)], k[2] == "combat")
            wav = os.path.join(out, "tmp.wav")
            soundfile.write(wav, y, 44100)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "5",
                            os.path.join(out, "%s_%02d.ogg" % (event, count[event]))], check=True)
            os.remove(wav)
        print(k, "worst match %.2f" % min(match))
    print("left out:", doubt)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if "--prompt" in sys.argv:
        i = sys.argv.index("--prompt")
        print(prompt(tuple(sys.argv[i + 1:i + 4])))
    elif "--cut" in sys.argv:
        cut(*sys.argv[sys.argv.index("--cut") + 1:])
    else:
        for k in S:
            print(k, len(S[k]), "lines", len(prompt(k)), "characters")
        print("total", sum(len(S[k]) for k in S), sum(len(prompt(k)) for k in S))
