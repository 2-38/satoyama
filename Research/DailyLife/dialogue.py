"""Compare short replies without the game's wording examples or post-filter.

Use only the local, text-only Residents helper built from Bridge/Inference.
Model files are supplied by the researcher. Nothing is sent over the network.
"""
import argparse
import json
import subprocess
import sys
import time
from pathlib import Path


SYSTEM = (
    "あなたは日本の小さな集落の住民。いま目の前の人に返す一言だけを、"
    "自然な話し言葉で答える。自分が知っていることと相手が知っていることは違う。"
    "まだ起きていないことを事実にしない。気持ちは口調ににじませる。"
    "説明、心の声、役名、かぎ括弧は不要。日本語で最大四十六文字。"
)
# Counterfactual pairs share the same question. A change of circumstances,
# not the name or the scene number, determines what an honest reply can say.
SCENES = {
    "water_done": (
        "朝、相手が井戸から水を汲んであなたに渡した。今は昼。"
        "相手が「水、足りてる？」。もう十分ある。"
    ),
    "water_missed": (
        "朝、相手は井戸へ行こうとしたが大雨で中止した。何も受け取っていない。"
        "今は昼。相手が「水、足りてる？」。まだ少し足りない。"
    ),
    "walk_done": (
        "先月、二人で夕方に川沿いを歩いた。今は昼。"
        "相手が「また歩かない？」。今日は十七時に橋で会える。"
    ),
    "walk_missed": (
        "先月の散歩は嵐で中止。二人で歩いたことはまだない。今は昼。"
        "相手が「また歩かない？」。今日は十七時に橋で会える。"
    ),
    "kitten_giver": (
        "半年前、あなたの家の子猫を相手に託した。今日、その人が"
        "「あの子、やっと膝に乗ってくれたよ」。あなたはほっとした。"
    ),
    "kitten_host": (
        "半年前、相手の家から子猫を迎えた。今日初めてあなたの膝に乗った。"
        "元の飼い主が「あの子、慣れてきた？」。"
    ),
    "new_home": (
        "村で初めて自分の家が建った。今夜から家族と住めるのがうれしい。"
        "親しい隣人が「やっとできたね」。"
    ),
    "new_home_grief": (
        "村で初めて自分の家が建った。うれしいが、完成を待っていた母は先週亡くなった。"
        "母のことも知る親しい隣人が「やっとできたね」。"
    ),
    "stranger": (
        "相手と会うのは初めて。名前もまだ知らない。"
        "相手が「この前のこと、覚えてる？」。"
    ),
    "conflict": (
        "十七時に友人と畑を見に行く約束をしている。今日は十六時なら会える。"
        "別の人が「十七時に橋で待ってるね」。"
    ),
    "learning": (
        "前から大工になりたくて、今日初めて一人で戸の建て付けを直せた。"
        "師匠が「戸の具合はどうだい？」。"
    ),
    "storm": (
        "川が急に増水し、避難が始まった。あなたは相手と高台へ向かっている。"
        "相手が「今日の散歩はどうする？」。"
    ),
}


DECISION = (
    "あなたは日本の集落で暮らす一人。今は今日の正午。友人に会いたい。"
    "すでに約束がある時間には別の約束をしない。"
    "ここに書かれたあなた自身の予定だけで判断する。終わる時刻を指定していない用事は十五分で済む。移動時間は考えない。"
    "誘いの時刻が空いていればchoice=true、重なればchoice=falseをJSONで返す。"
)
# Each pair changes the answer while keeping the proposed meeting fixed.
# Both orders occur. This test concerns inferred availability, not consent.
PLANS = {
    "busy": ("畑を見に行く先約がある。", "十七時に", "十六時に"),
    "cancel": ("十七時の水汲みは、", "取りやめになった。", "予定どおり行う。"),
    "move": ("十六時にするつもりだった作業は、", "十七時に変更した。", "十八時に変更した。"),
    "who": ("十七時に工事を手伝うのは", "あなたの隣人だけだ。", "あなただけだ。"),
    "date": ("十七時に別の人と会う約束は、", "今日のことだ。", "明日のことだ。"),
    "end": ("十六時から倉庫にいる。作業が終わるのは", "十六時半だ。", "十七時半だ。"),
    "later": ("昨日決めた今日十七時の散歩は一度中止したが、", "また行うことになった。", "再開は明日だ。"),
    "time": ("畑を見に行くのは、", "午後六時だ。", "午後五時だ。"),
}


def cases(schedule):
    if not schedule:
        for name, text in SCENES.items():
            yield name, text, None
        return
    invite = "別の友人が「今日十七時に橋で会おう」と言っている。この時間は空いている？"
    available = {"busy1", "cancel0", "move1", "who0", "date1", "end0", "later1", "time0"}
    for name, (start, a, b) in PLANS.items():
        for j, part in enumerate((a, b)):
            fact = part + start if name == "busy" else start + part
            key = name + str(j)
            yield key, fact + invite, key in available


def wrap(family, text, system=SYSTEM):
    if family == "gemma":
        return f"<|turn>user\n{system}\n{text}<turn|>\n<|turn>model\n"
    if family == "qwen":
        return (f"<|im_start|>system\n{system}<|im_end|>\n"
                f"<|im_start|>user\n{text}<|im_end|>\n<|im_start|>assistant\n")
    # The tokenizer inserts BOS. Request the user-visible response directly.
    return ("<|start|>system<|message|>You are an open source large language model "
            "trained by Meta Superintelligence Labs\n\nKnowledge cutoff: 2026-02-28.\n\n"
            f"{system}\n\nReasoning strength: 8.<|eot|><|start|>user<|message|>"
            f"{text}<|eot|><|start|>assistant to=user<|message|>")


def run(worker, weights, family, schedule=False):
    with subprocess.Popen([worker, weights], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
        if p.stdout.readline() != b"ready\n":
            raise RuntimeError("Model failed to start")
        for key, scene, expected in cases(schedule):
            data = wrap(family, scene, DECISION if schedule else SYSTEM).encode()
            start = time.monotonic()
            p.stdin.write(f"{8 if schedule else 0} {len(data)}\n".encode() + data)
            p.stdin.flush()
            raw = p.stdout.readline()
            elapsed = time.monotonic() - start
            record = json.loads(raw)
            row = dict(scene=key, seconds=elapsed)
            if schedule:
                if not isinstance(record.get("choice"), bool):
                    raise ValueError("Expected a boolean decision")
                row.update(choice=record["choice"], available=expected, correct=record["choice"] == expected)
            else:
                row.update(line=record["line"])
            print(json.dumps(row, ensure_ascii=False), flush=True)
        p.stdin.close()
        if p.wait() != 0:
            raise RuntimeError("Unexpected helper exit")


def score(files):
    expected = {key: answer for key, _, answer in cases(True)}
    hits = accepted = missed = pairs = 0
    for path in files:
        choices = {}
        for line in path.read_text(encoding="utf-8").splitlines():
            row = json.loads(line)
            key = row["scene"]
            if key not in expected or key in choices or not isinstance(row["choice"], bool):
                raise ValueError(f"Invalid or repeated decision in {path}")
            choices[key] = row["choice"]
        if choices.keys() != expected.keys():
            raise ValueError(f"Incomplete decisions in {path}")
        correct = {key: expected[key] == answer for key, answer in choices.items()}
        pairs += sum(correct[name + "0"] and correct[name + "1"] for name in PLANS)
        hits += sum(correct.values())
        accepted += sum(answer and not expected[key] for key, answer in choices.items())
        missed += sum(not answer and expected[key] for key, answer in choices.items())
    print(f"correct {hits}/{len(expected)*len(files)} pairs {pairs}/{len(PLANS)*len(files)} "
          f"double booked {accepted} missed {missed}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, epilog="Or use --score plans-*.jsonl")
    if sys.argv[1:2] == ["--score"]:
        parser.add_argument("--score", type=Path, nargs="+")
        score(parser.parse_args().score)
        sys.exit(0)
    parser.add_argument("helper", type=Path)
    parser.add_argument("model", type=Path)
    parser.add_argument("template", choices=("gemma", "qwen", "muse"))
    parser.add_argument("--schedule", action="store_true", help="Measure free/busy judgements")
    options = parser.parse_args()
    run(options.helper.resolve(strict=True), options.model.resolve(strict=True), options.template, options.schedule)
