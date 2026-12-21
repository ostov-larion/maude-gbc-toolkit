# GBC Toolkit (Maude)

Тулкит для работы с **Game Boy Color ROM** (переводы, ромхаки) в виде
исполняемых формальных модулей на языке **Maude** (rewriting logic).
Большая часть функциональности написана в equational-подмножестве (`fmod`),
поэтому её функции полностью вычислимы: `reduce` даёт нормальную форму.
Отдельная bounded transition layer использует `mod`/`rl` для поиска
переходов абстрактного SM83/MBC1-состояния; это не цикл-точный эмулятор.

Проверено на Maude **3.5.1**. Зависимости — только стандартная библиотека
Maude (`STRING`, `CONVERSION`, `LIST`, `BOOL`, `NAT`). Batch report и все
аналитические правила находятся в Maude.

---

## Быстрый старт

```bash
# 1. Быстрая triage: отредактируйте настройки в
#    maude/gbc-rom-report-file.maude, затем запустите один Maude процесс
cd maude
maude -allow-files -no-banner gbc-rom-report-file.maude
cd ..

# 2. Прогнать тесты (нужен бинарник Maude 3.x)
tests/run-tests.sh /path/to/maude
#    либо: MAUDE=/path/to/maude tests/run-tests.sh

# 3. Загрузить patch/text тулкит в интерактивной сессии Maude
cd maude
MAUDE_LIB=. maude
Maude> load gbc-patch.maude .
Maude> reduce headerInfo(parseHex("00 11 22")) .

# 4. Для decoder/CFG начните отдельный чистый процесс
cd maude
MAUDE_LIB=. maude
Maude> load gbc-cfg.maude .
Maude> reduce sm83DisasmRange(parseHex("00 c3 50 01"), 0, 256, 1, 4) .

# 5. Проверить compact GBImage source в Maude
cd ..
ulimit -s unlimited
/home/user/maude-bin/maude -no-banner tests/rom-image-tests.maude

# 6. Прочитать настоящий бинарный .gb/.gbc самим Maude через FILE objects
cd tests
MAUDE_LIB=../maude /home/user/maude-bin/maude \
  -allow-files -no-banner rom-file-tests.maude

# 7. Проверить bounded SM83/MBC1 transition layer отдельно
cd ..
/home/user/maude-bin/maude -no-banner maude/gbc-sm83-transition.maude
```

В `gbc-rom-report-file.maude` редактируются только `reportRomPath`,
`reportEntries`, `reportBudget` и поля `reportDisasm*`. Default seeds — reset
plus five interrupt-vector candidates; явный `smEntry(...)` список заменяет
их. `reportDisasmLimit = 0` отключает linear probe, `reportBudget = 0`
отключает exploration CFG. Итоговый `runResult(String)` содержит header,
disassembly и CFG; `runError(String)` сообщает об ошибке FILE. Image
disassembly rows имеют статус `complete`/`truncated`, поэтому absent operand
byte не принимается за реальный ноль. CFG и linear probe ограничены явными
budget/limit; global checksum по-прежнему требует полного прохода по image.

> **Важно про стек.** Maude по умолчанию имеет маленький лимит стека; на ROM
> в десятки КБ возможен `Fatal error: stack overflow`. Перед запуском:
> `ulimit -s unlimited`. Раннер делает это сам.

### Новая bounded analysis layer

Для SM83-декодирования, explicit-entry CFG, xrefs, CPU-to-file mapping и
MBC1 snapshot semantics см. [`docs/sm83.md`](docs/sm83.md) и
[`docs/rom-analysis-workflow.md`](docs/rom-analysis-workflow.md). Для внешних
ROM без разворачивания полного `GBStr` используйте `gbc-rom-image.maude` и
`gbc-cfg-image.maude`: переданный `GBImage` материализует только малое окно
байт, нужное текущей инструкции. Для прямого чтения бинарного `.gb/.gbc`
самим Maude используйте `gbc-rom-file.maude` или `gbc-rom-cfg-file.maude`,
запускайте `erew` с `-allow-files`; reader использует native `FILE`, chunked
`getChars`/EOF и возвращает `gbFileLoaded(GBImage)` либо `gbFileFailed`.
Для исполняемых bounded-переходов
CPU/MBC см. [`docs/transition-model.md`](docs/transition-model.md).
Анализ всегда ограничен явными seeds, состояниями и диапазонами: линейный
sample банка 2/3 не считается доказанным кодом, а глобальной эвристики
code/data в toolkit нет. Актуальный список незавершённых возможностей —
[`TODO.md`](TODO.md).

Для интерактивного использования `gbc-rom-report.maude` предоставляет
`gbRomHeaderReport(GBImage)`, `gbRomCfgReport(GBImage, Entries, Budget)` и
полный `gbRomReport(...)`; image header/checksum доступны через
`gbc-image-header.maude` без построения полного `GBStr`.

---

## Структура проекта

```
gbc-toolkit/
├── README.md
├── maude/
│   ├── gbc-core.maude       GBStr, hex, slices and byte utilities
│   ├── gbc-bits.maude       bit operations, CRC32 and endian readers
│   ├── gbc-num.maude        UPS/BPS variable-length numbers
│   ├── gbc-header.maude     cartridge header, MBC labels and checksums
│   ├── gbc-banked.maude     ROM banks, CPU map and MBC primitives
│   ├── gbc-text.maude       explicit `.tbl` tables and text codecs
│   ├── gbc-romtext.maude    pointers, free-space and insertion helpers
│   ├── gbc-patch.maude      IPS/UPS/BPS creation, parsing and application
│   ├── gbc-gfx.maude        2bpp/4bpp tiles and palettes
│   ├── gbc-gfx-dump.maude   bounded graphics dump/serialization helpers
│   ├── gbc-gfx-profile.maude explicit graphics layouts and profiles
│   ├── gbc-music.maude      APU events, notes and MIDI baseline
│   ├── gbc-music-profile.maude explicit music-engine profiles
│   ├── gbc-font.maude       BDF/PSF/raw fonts and tile insertion
│   ├── gbc-font-scan.maude  BDF-guided classifier and font-region search
│   ├── gbc-string-scan.maude bounded font-guided string discovery and strings.tsv
│   ├── gbc-image-text.maude  bounded GBImage candidate windows and linear scan
│   ├── gbc-sm83.maude       complete base/CB SM83 decoder metadata
│   ├── gbc-cfg.maude        explicit-entry, bank-aware bounded CFG/xrefs
│   ├── gbc-rom-image.maude  compact hex/binary ROM image source
│   ├── gbc-image-header.maude image-backed header/checksum probes
│   ├── gbc-cfg-image.maude  image-backed disassembly and bounded CFG
│   ├── gbc-rom-report.maude composable bounded triage report
│   ├── gbc-rom-report-file.maude standalone Maude batch entry point
│   ├── gbc-rom-file.maude   native FILE binary ROM reader
│   ├── gbc-rom-cfg-file.maude reader plus image-backed CFG path
│   ├── gbc-rom-file-core.maude shared FILE reader state machine
│   ├── gbc-sm83-transition.maude
│   │                         bounded SM83/MBC1 rewrite semantics
│   └── gbc-dump.maude       bounded token/command dump helpers
├── docs/                    architecture, workflows, CFG, ROM and transition notes
├── TODO.md                 capability ledger and completion criteria
└── tests/
    ├── toolkit-tests.maude  626 search + 626 vu-narrow obligations
    ├── transition-proof-tests.maude
    │                         59 search + 58 vu-narrow obligations
    ├── opcode-coverage-tests.maude
    │                         409 search + 409 vu-narrow obligations
    ├── rom-image-tests.maude
    │                         20 search + 20 vu-narrow obligations
    ├── rom-file-tests.maude  native FILE, chunk/EOF, CFG and error checks
    ├── fixtures/             synthetic `.gb`/`.gbc` binary loader fixtures
    ├── transition-counterexample-tests.maude
    │                         3 expected no-solution checks
    ├── run-tests.sh         regression runner and warning/error checks
    └── tetris-header.sh     independent external-ROM validation
```

The foundational load order is:

```text
gbc-core → gbc-bits / gbc-num → gbc-header → gbc-banked → gbc-sm83 → gbc-cfg
                                              ├→ gbc-rom-image → gbc-cfg-image ┐
                                              │                                ├→ gbc-rom-report
                                              └→ gbc-image-header ─────────────┘
                                              ├→ gbc-rom-file / gbc-rom-cfg-file (`erew`, native FILE)
                                              ├→ gbc-sm83-transition (separate mod/rl layer)
                                              └→ optional text, graphics, music, font and patch profiles
```

The `load` statements inside the Maude files are the source of truth for
imports. Start a fresh Maude process for each experiment; see
[`docs/architecture.md`](docs/architecture.md) and
[`docs/rom-analysis-workflow.md`](docs/rom-analysis-workflow.md) for the full
module map and reproducible loading examples.

---

## Модель данных

### `GBStr` — байтовая строка

```maude
sort GBStr .
op eps : -> GBStr [ctor] .
op p : Nat -> GBStr [ctor] .
op _∙_ : GBStr GBStr -> GBStr [ctor assoc id: eps] .
```

Плоская конкатенация байтов `p(N)`, `0 ≤ N ≤ 255`. Конструкторы **не**
нормализуются автоматически (нет ACU-уравнений), поэтому строки можно
сравнивать структурно (`==`), а срезы делать линейно и без перестановок.

| Функция | Смысл |
|---|---|
| `gbLen(S)` | длина в байтах |
| `at(S, i)` | байт с индексом `i` (вне диапазона → `0`) |
| `gb("text")` | строковый литерал → байты (ASCII) |
| `str(S)` | байты → строковый литерал (для печати) |
| `parseHex("0A 1f")` | hex → байты (пробелы/`:`/регистр — любые) |
| `dump(S)` | байты → hex через пробел |
| `hex(n)`, `hex4(n)`, `hex8(n)` | hex-форматирование (1/2/4 байта) |
| `slice(S, off, cnt)` | срез |
| `take(S, n)`, `drop(S, n)` | префикс / остаток |
| `replace(S, off, cnt, B)` | замена среза (длина может отличаться) |
| `gbRepeat(b, n)`, `zeros(n)` | повтор байта / нули |
| `sumBytes(S)` | сумма байтов |
| `gbFind(S, needle)` | позиция вхождения или `-1` |

### Соглашения по частичной арифметике

В Maude `Nat - Nat` — частичная операция (может дать `Int`). В тулките этого
избегают: где возможен выход в минус, используется `sd(a, b)` (усечённое
вычитание) или модульная арифметика. Поэтому все нормальные формы остаются
в `Nat`/`GBStr`.

---

## 1. Заголовок картриджа (`gbc-header.maude`)

Поля по смещениям `0x0104`–`0x014F`:

| Функция | Смещение | Что возвращает |
|---|---|---|
| `gbTitle(ROM)` | 0x134 | title, 15 байт, хвостовые нули отброшены |
| `gbCgbFlag(ROM)` | 0x143 | `0x80` CGB-совместимая, `0xC0` CGB-only |
| `platform(ROM)` | — | `"DMG"` / `"CGB-compatible"` / `"CGB-only"` |
| `gbLicNew(ROM)` | 0x144 | new licensee (2 ASCII) |
| `gbSgbFlag(ROM)` | 0x146 | SGB-флаг |
| `gbCartType(ROM)` | 0x147 | код MBC |
| `mbcName(code)` | — | `"MBC5+RAM+BATTERY"` и т.п. |
| `gbRomSizeCode(ROM)` | 0x148 | код размера ROM |
| `romSizeKb(code)` | — | `32 << code` КБ |
| `gbRamSizeCode(ROM)` | 0x149 | код размера RAM |
| `ramSizeBytes(code)` | — | байты RAM |
| `gbDestination(ROM)` | 0x14A | 0 Japan / 1 overseas |
| `gbVersion(ROM)` | 0x14C | mask ROM version |
| `gbHeaderChecksum(ROM)` | 0x14D | сохранённая сумма |
| `gbGlobalChecksum(ROM)` | 0x14E–F | big-endian |

Контрольные суммы:

```maude
hdrChecksumCalc(ROM)      --- пересчёт: (256 - ((sum(0x134..0x14C)+25) mod 256)) mod 256
globalChecksumCalc(ROM)   --- сумма всех байт, кроме 0x14E-0x14F, mod 65536
hdrChecksumOk(ROM)        --- Bool
globalChecksumOk(ROM)     --- Bool
fixHeaderChecksum(ROM)    --- записать правильный 0x14D
fixGlobalChecksum(ROM)    --- записать правильные 0x14E-0x14F
fixChecksums(ROM)         --- обе суммы
```

Для compact binary input те же probes доступны без полного разворачивания
ROM в `GBStr` (`gbc-image-header.maude`):

```maude
gbImageTitle(Image)          --- title с удалением только хвостовых нулей
gbImageHeaderChecksumCalc(Image)
gbImageGlobalChecksumCalc(Image)  --- chunked sum, без full-image GBStr
gbImageHeaderInfo(Image)     --- та же сводка, что headerInfo
```

Правка заголовка (со всеми вытекающими правками полей):

```maude
setTitle(ROM, "NEWTITLE")     --- 15 байт, добивает нулями
setCgbFlag(ROM, 128)          --- 0x80
setCartType(ROM, 27)          --- MBC5+RAM+BATTERY
headerInfo(ROM)               --- сводка одной строкой (см. ниже)
```

Пример `headerInfo`:

```
title=[TESTGAME] platform=DMG cart=MBC5+RAM+BATTERY rom=32KB ram=0B
ver=0 hdrCk=OK:12 calc=12 globCk=OK:02e7 calc=02e7
```

---

## 2. Банки и адресное пространство (`gbc-banked.maude`)

```maude
BANK-SIZE                 --- 16384
romBanks(ROM)             --- gbLen(ROM) / 16384
bank(ROM, k)              --- банк целиком (16 КБ) или eps
fileOffset(bank, off)     --- файловый сдвиг
bankOfOffset(off)         --- номер банка по сдвигу
byteAt(ROM, off)          --- байт
wordLE(ROM, off)          --- 16 бит LE
wordBE(ROM, off)          --- 16 бит BE
dwordLE(ROM, off)         --- 32 бита LE
```

Адресное пространство CPU:

```maude
romAt(ROM, addr, romBank)     --- байт по адресу CPU 0..0x7FFF с окном банка
romAtMB(ROM, addr, MBCState)  --- то же с учётом состояния MBC
romWordAt(ROM, addr, romBank) --- 16-битное слово по адресу CPU
region(addr)                  --- "ROM0"/"ROMX"/"VRAM"/"EXTRAM"/"WRAM0"/
                                 "WRAMX"/"ECHO"/"OAM"/"UNUSABLE"/"IO"/"HRAM"/"IE"
```

Состояние контроллера:

```maude
initMBC                         --- mbc(1, 0, 1)
mbcSetRomBank(M, n)             --- n=0 → 1 (как в MBC1/MBC3)
mbcSetRamBank(M, n)
mbcSetRamEnabled(M, 0|1)
mbcRomBank(M), mbcRamBank(M)
```

---

## 3. Таблицы символов и кодек текста (`gbc-text.maude`)

Таблица — мультимножество записей `tent(code, "символы")`:

```maude
sort TableEntry Table .
subsort TableEntry < Table .
op tent : Nat String -> TableEntry [ctor] .
op tnil : -> Table [ctor] .
op _⁏_ : Table Table -> Table [ctor assoc comm id: tnil] .
```

### Формат `.tbl` (Thingy)

```
; комментарий
00=<END>
4f=<NL>
41=A
50= 
80=\x41
```

* `HH=текст` — код байта (ровно 2 hex-цифры) и его символы до конца строки;
* escape-последовательности: `\n`, `\r`, `\t`, `\\`, `\xHH`;
* пустые строки и строки, начинающиеся с `;` или `#`, игнорируются.

```maude
parseTbl("00=<END>\n41=A\n")     --- String → Table
asciiTable                        --- встроенная таблица 0x20..0x7E
tSize(T), tFind(T, code), hasEntry(T, code)
```

> **Важно:** у Game Boy / GBC нет единой стандартной кодировки игровых
> строк. `asciiTable` — только удобная таблица 0x20..0x7E; применять её к ROM
> можно лишь после подтверждения, что игра использует такие коды. Для игрового
> текста нужна таблица конкретной игры и её правила терминаторов/управляющих кодов.

### Кодеки

```maude
decode(bytes, T)          --- байты → строка; неизвестный байт → "<hh>"
decodeRaw(bytes, T)       --- неизвестный байт → char(code)
decodeUntil(bytes, T, L)  --- читать до первого байта из списка L (терминаторы)
decodeN(bytes, n, T)      --- ровно n байт
encode("text", T)         --- строка → байты; жадное (longest-match) кодирование
```

Особенности `encode`:

* на каждой позиции выбирается **самая длинная** запись таблицы, совпадающая
  с началом остатка строки (важно для многобайтовых/слоговых кодировок);
* символ, которого нет в таблице, кодируется как `?` (`0x3F`);
* для одинаковой длины берётся первая найденная запись.

---

## 4. Текст внутри ROM (`gbc-romtext.maude`)

Типовые соглашения GBC-переводов: строка лежит в переключаемом банке
(`0x4000`–`0x7FFF`), указатель на неё — 2 байта little-endian (адрес в банке),
терминатор — один байт (`0x00`, `0x50`, …).

```maude
wordLE16(ROM, off)               --- 16-битное LE-слово
setWordLE16(ROM, off, value)
bankBase(bank)                   --- bank * 16384
derefPtr(ROM, ptrOff, bank)      --- файловый сдвиг строки по указателю
readPtrString(ROM, ptrOff, bank, T, terminators)  --- декодировать строку
ptrValueFor(bank, fileOffset)    --- значение указателя 0x4000 + (off - bankBase)
```

Свободное место:

```maude
bankUsed(ROM, bank)      --- занято байт в начале банка (до последнего ненулевого + 1)
freeStart(ROM, bank)     --- файловый сдвиг начала свободного хвоста
freeSpace(ROM, bank)     --- сколько байт свободно
findFreeBank(ROM, need)  --- номер банка с достаточным хвостом или -1
```

> Защитный байт «+1» в `bankUsed` нужен потому, что нулевой терминатор
> строки неотличим от выравнивающих нулей: без него вставка затирала бы
> последний `00` строки в банке.

Скрипт вставки — список операций с ожидаемым содержимым:

```maude
patch(off, newBytes, expect)   --- заменить байты по сдвигу off;
                               --- expect = eps  → без проверки;
                               --- иначе применять только если старые байты совпали
;  / pnil                      --- композиция (инфиксный оператор из gbc-romtext), pnil — пустой скрипт

applyScript(ROM, S)    --- применить скрипт
scriptFits(ROM, S)     --- все ли expect совпадают
scriptStats(ROM, S)    --- сколько операций применится
```

Вставка строки с перенаправлением указателя:

```maude
insertString(ROM, ptrOff, bank, freeOff, encoded, terminator)
insertStringAuto(ROM, ptrOff, bank, encoded, terminator)   --- freeOff берётся сам
```

Пример из тестов:

```maude
insertStringAuto(textRom, 16, 1, encode("HELLO", asciiTable), p(0))
```

---

## 5. Патчи (`gbc-patch.maude`, `gbc-num.maude`, `gbc-bits.maude`)

```maude
diffRom(romA, romB)     --- PatchScript: серии подряд идущих различий
                        --- обратный патч: diffRom(romB, romA)
```

### IPS

```maude
ipsMake(script)         --- PatchScript → IPS-байты ("PATCH" ... "EOF")
ipsApply(rom, ips)      --- применить IPS (обычные и RLE-записи)
ipsRecs(ips)            --- число записей
```

* запись: `3 байта offset (BE)`, `2 байта size (BE)`, данные;
* `size == 0` → RLE: `2 байта длины`, `1 байт значения`;
* записи длиннее 65535 байт разбиваются на несколько автоматически;
* усечение ROM после `EOF` не поддерживается (ROM не укорачивается).

### VLN-числа (`gbc-num.maude`)

Форматы UPS и BPS используют 7-битные числа **особой** кодировки (не LEB128):

```maude
decodeNum(bytes, limit)  --- → NumRes: nrVal(…) значение, nrRest(…) остаток
encodeNum(n)             --- Nat → GBStr
signedDecode(n)          --- знаковое смещение BPS: 2k → +k, 2k+1 → −k
signedEncode(i)          --- обратное преобразование
```

`limit` — защита от зацикливания на битом патче: при превышении возвращается
`limit + 1`. Кодирование: от младших 7 бит, у не последнего байта снимается
старший бит, а из оставшегося числа дополнительно вычитается 1 (декодер
соответственно прибавляет сдвиг).

### UPS

```maude
upsIsUps(b)              --- начинается ли с "UPS1"
upsSrcSize(b), upsDstSize(b)
upsCrcSrc(b), upsCrcDst(b), upsCrcPatch(b)
upsPatchCrcOk(b)         --- сходится ли CRC32 самого патча
upsCheck(b)              --- "OK UPS src=… dst=… crcSrc=… crcDst=… crcPatch=…"
upsXorString(src, dst)   --- посимвольный XOR (с дополнением нулями)
upsHunks(xorString)      --- ханки: VLN-skip, XOR-байты, терминатор 0x00
upsMake(src, dst)        --- создать UPS (двунаправленный)
upsApply(rom, ups)       --- применить; направление (вперёд/назад) определяется
                         --- по размеру и CRC32; при несовпадении ROM не меняется
upsTest(rom, ups)        --- "OK UPS forward dst=…" / "…backward…" / причина отказа
```

* заголовок: `"UPS1"`, VLN `|src|`, VLN `|dst|`, затем ханки, затем три CRC32 LE
  (source, target, patch — по всему файлу до последних 4 байт);
* каждый записанный байт (включая терминатор `0x00`) расходует один байт
  исходника, поэтому позиция в источнике равна числу записанных байт;
* чтение за концом исходника даёт `0x00`.

### BPS

```maude
bpsIsBps(b)
bpsSrcSize(b), bpsDstSize(b), bpsMetaSize(b), bpsMeta(b)
bpsBody(b)               --- поток действий (без заголовка и CRC)
bpsCrcSrc(b), bpsCrcDst(b), bpsCrcPatch(b), bpsPatchCrcOk(b)
bpsCheck(b)              --- "OK BPS src=… dst=… meta=… crcSrc=… crcDst=… crcPatch=…"
bpsInfo(b)               --- "BPS1 src=… dst=…" или "not a BPS1 patch"
bpsApply(rom, bps)       --- применить
bpsTest(rom, bps)        --- "OK BPS dst=…" / причина отказа
bpsDisasm(b)             --- действия текстом:
                         --- "SourceRead len=4; TargetRead len=4; SourceCopy len=… delta=…; …"
bpsMake(src, dst, meta)  --- создать BPS (схема SourceRead/TargetRead)
```

Действия: `data = VLN; action = data & 3; len = (data >> 2) + 1`

| Код | Действие | Смысл |
|---|---|---|
| 0 | SourceRead | копия `source[outLen…]` |
| 1 | TargetRead | `len` литеральных байт из патча |
| 2 | SourceCopy | `SourceRelative += ±(VLN >> 1)`, затем копия из source |
| 3 | TargetCopy | `TargetRelative += ±(VLN >> 1)`, копия из уже записанного target (перекрытие = RLE) |

### Общий диспетчер

```maude
patchType(b)             --- "IPS" / "UPS" / "BPS" / "unknown"
patchApply(rom, patch)   --- применить патч любого из трёх форматов
patchInfo(patch)         --- сводка
```

### Кросс-проверка с Flips

Фикстуры `flipsSrc / flipsDst / flipsBps / flipsIps` в тестах сгенерированы
настоящим [Flips](https://github.com/Alcaro/Flips). Проверено:

* мой `upsApply`/`bpsApply` применяют патчи Flips байт-в-байт (`upsTest`/`bpsTest` → OK);
* мой `upsMake` даёт **побайтно тот же** UPS-файл, что и Flips;
* `upsMake`/`bpsMake` принимаются `flips --apply`, результат совпадает с целевым ROM;
* `bpsDisasm` разбирает поток действий Flips, включая `TargetCopy` с перекрытием.

---

## 5а. Битовые утилиты (`gbc-bits.maude`)

```maude
xor8(a, b), xor32(a, b)      --- XOR значений
bitAt(n, k)                  --- бит k (0..)
bits(n, lo, count)           --- группа бит
pow2b(k)                     --- 2^k
crc32(bytes)                 --- CRC32 (zlib), 32 бита
crc32Hex(bytes)              --- та же сумма как 8 hex-цифр
crc32Cont(state, bytes)      --- продолжение вычисления с заданного состояния
rdLE16/rdLE32/rdBE16/rdBE32  --- чтение чисел из байтов
le16/le32/be16/be32          --- упаковка чисел в байты
padTo(bytes, n)              --- дополнить нулями до n байт
cmpStr(a, b)                 --- лексикографическое сравнение (-1/0/1)
```

CRC32: полином `0xEDB88320`, начальное состояние `0xFFFFFFFF`, финальный XOR
`0xFFFFFFFF`. Контроль: `crc32("123456789") = 0xCBF43926`.

---

## 5б. Графика (`gbc-gfx.maude`)

Тайлы Game Boy:

* **2bpp** (DMG и обычные спрайты GBC): 16 байт = 8 пар `lo, hi`; цвет пикселя
  `bit(lo) + 2*bit(hi)`, пиксели читаются от старшего бита к младшему (слева
  направо);
* **4bpp** (GBC): 32 байта = два 2bpp-плана подряд: первый даёт цвета 0..3,
  второй добавляет +4;
* экран 160×144 = 20×18 тайлов.

```maude
tileSize(depth)              --- 16 для 2, 32 для 4
getTile(data, depth, n)      --- n-й тайл из блока
tile2Pixel(t, x, y)          --- цвет пикселя (0..3)
tile4Pixel(t, x, y)          --- цвет пикселя (0..15)
tilePixel(t, depth, x, y)    --- общий вход
tileArt(t, depth)            --- ASCII-арт тайла: 8 строк по 8 символов + "\n"
tileArtFlat(t, depth)        --- одна строка, строки через "/"
tileRowArt(t, depth, y, x)   --- одна строка арта
tilesCount(data, depth), tilesArt(data, depth)
tileInMap(map, n)
screenLine(tiles, map, depth, cols, row, y, x)   --- строка y экрана
screenArt(tiles, map, depth, cols, rows)         --- несколько строк экрана
```

Символы арта: 2bpp — `.` `o` `O` `#`; 4bpp — `.` `:` `-` `=` `+` `*` `#` `%` `@`.

Палитры GBC (RGB555, 5 бит на канал, порядок бит `bgr555`):

```maude
rgb555(r, g, b)     --- упаковать цвет (0..31 на канал)
palR(c), palG(c), palB(c)         --- каналы 0..31
palR8(c), palG8(c), palB8(c)      --- каналы 0..255
palHex(c)           --- "#rrggbb"
palName(c)          --- ближайшее имя: "black" / "white" / "red" / …
palSize(depth)      --- 8 байт для 2bpp, 16 для 4bpp
palGet(pal, i), palSet(pal, i, color)
palHexes(pal, n), palNames(pal, n)
```

Правка пикселя:

```maude
editPixel(tile, depth, x, y, color)   --- новый тайл
setBit(byte, pos, val)                --- установка бита (pos 0..7)
```

---

## 5в. Музыка (`gbc-music.maude`)

Формат «потока APU» — журнал записи в регистры звукового чипа:

| Тег | Данные | Смысл |
|---|---|---|
| `0x01` | `смещ данные` | запись в регистр `0xFF00 + смещ` (3 байта) |
| `0x02` | `тики` (LE16) | задержка в 1/60 с |
| `0x00` | — | конец потока |

Регистры APU доступны как константы: `NR10`…`NR14`, `NR21`…`NR24`,
`NR30`…`NR34`, `NR41`…`NR44`, `NR50`, `NR51`, `NR52` (полные адреса
`0xFF10` и т.д.), `regName(addr)` — имя или `"FFe8"`.

```maude
evKind(tag)                --- "WRITE" / "WAIT" / "END" / "BAD"
evTag(s), evAddr(s), evData(s), evRest(s)   --- разбор события
streamText(s)              --- "WRITE NR13=40; WRITE NR14=86; WAIT 60; END"
countWait(s), totalTicks(s)
ch1Freq(lo, nr14)          --- 11-битное значение частоты канала 1
ch1Trigger(nr14)           --- взведён ли бит 7
ch1FreqOf(stream)          --- частота по всему потоку
freqToReg(hz), regToFreq(v)--- перевод значение ↔ Гц: 131072 / (2048 - v)
noteName(n)                --- "A4" (0 = C-1, 57 = A4)
noteLetter(n)              --- "C" … "B"
noteFreq(n)                --- Гц по равномерной темперации от A4 = 440
nearestNote(hz)            --- ближайшая нота
noteOfReg(lo, nr14)        --- нота по регистрам канала 1
```

MIDI (файл типа 0, PPQ 24, темп 150 BPM, одна 1/60 с = 10 MIDI-тиков):

```maude
mvlq(n)                    --- переменная длина MIDI (обычная, 7 бит на байт)
midiHeader(ntracks)        --- "MThd" + блок заголовка
midiChunk("MTrk", body)    --- блок трека
midiFile(stream)           --- APU-поток → готовый MIDI-файл
midiFromNotes(pairs)       --- пары (нота, тики) → MIDI-файл
endOfTrack, tempoMeta(us), noteOn(note, vel), noteOff(note, vel)
```

Трекерный текст:

```maude
pad(s, width, filler)
trackerHeader              --- "step| note | tick | "
trackerLine(step, ch, note)
trackerNote(step, note, ticks)
```

Проверено сторонним парсером: `mido` читает сгенерированный `midiFile`
(тип 1, PPQ 24, set_tempo 400000, пары note_on/note_off, end_of_track).

---

## 5г. Ограниченная модель исполнения SM83/MBC1 (`gbc-sm83-transition.maude`)

Это отдельная `mod` с правилами `rl`, а не продолжение equational CFG.
Состояние явно содержит ROM, MBC1 snapshot, PC/SP, регистры A/F/B/C/D/E/H/L,
IME, HALT/STOP, IE/IF, фазу fetch/execute и bounded RAM/stack image.

Текущая executable-поверхность включает:

* MBC1 mode 0/1: raw/effective low bank, high bank, fixed/switchable ROM
  windows, external-RAM enable/banking и адресные read/write helpers;
* abstract interrupt priority/vector/stack dispatch;
* generic base `INC`/`DEC` 8-bit forms, immediate `LD r,d8` and immediate
  ALU groups, `LD r,r'` (`0x40–0x7F`, кроме `HALT`) и register ALU groups
  `ADD/ADC/SUB/SBC/AND/XOR/OR/CP` (`0x80–0xBF`);
* selected 16-bit pair operations: `LD BC/DE/HL/SP,d16`, `INC/DEC rr`,
  `ADD HL,rr`, `PUSH/POP rr` (including AF flag-nibble masking), and `RST
  00/08/10/18/20/28/30/38` stack/vector effects;
* accumulator `RLCA`/`RRCA`/`RLA`/`RRA`, plus `SCF`, `CCF`, `CPL`, CB
  rotate/shift, `BIT`, `RES`, `SET`, включая `(HL)` helpers;
* selected dedicated rules: `NOP`, `STOP`, `JR`, `LD A,d8`, `CP d8`, `JP`,
  conditional `CALL`/`RET`, unconditional `CALL`/`RET`, `RETI`, `JP (HL)`,
  `EI`, `DI`, `HALT`, `LD (a16),A`;
* explicit `unsupported` and `illegal` phase states instead of silently
  treating out-of-domain phases as executable code; the machine-readable base
  inventory records 143 generic, 102 dedicated, 11 illegal, and 0 unsupported
  byte values, while the CB inventory covers all 256 second bytes;
* equation-based opcode dispatch and address-region dispatch, rather than
  nested conditional ladders.

PC advances abstractly by one base byte, two-byte immediate instruction,
three-byte pair load, or two-byte CB instruction. This is not a cycle model.
`tests/opcode-coverage-tests.maude` checks the machine-readable inventory and
exhaustive generic-base/CB dispatch witnesses (409 `search` plus 409
`vu-narrow` obligations). The model also records explicit contracts for
`EI`/`DI`, `HALT`/`STOP`, `RETI`, interrupt priority, and the HALT-bug boundary.
Complete dedicated-instruction semantics, peripheral timing, PPU/timer/DMA
state, and full dynamic MBC execution remain **not** implemented. Proof details
and the current scope ledger are in
[`docs/transition-model.md`](docs/transition-model.md) and [`TODO.md`](TODO.md).

## 5д. Растровые шрифты (`gbc-font.maude`)

Модуль закрывает цепочку «внешний шрифт → ROM-хак»: разбор чужого
растрового шрифта, приведение к стилю нативного шрифта Game Boy (8×8,
1 бит на пиксель), сборка тайлов в формате консоли и вставка в банк.

### Модель глифа

```maude
sort Glyph .
op gl : Nat Nat GBStr -> Glyph [ctor] .   --- ширина, высота, строки
```

* ширина `w` ≤ 8 пикселей, высота `h` — число строк;
* `rows` — `GBStr` из `h` байт; байт `y` — строка пикселей, бит 7 = `x = 0`,
  то есть пиксели идут от старшего бита к младшему. Это то же соглашение,
  что у 2bpp-тайлов Game Boy (`gbc-gfx.maude`) и у сырых шрифтов FON/FNT/PSF;
* строки за пределами `h` считаются нулевыми, биты правее `w` гасятся
  маской (`maskW`).

```maude
glW(G), glH(G), glRows(G)     --- размеры и строки
glPix(G, x, y)                --- пиксель: 1 — чернила, 0 — фон
glRowByte(G, y)               --- строка как байт (с маской по ширине)
glyphEmpty                    --- пустой глиф 8×8
mkGlyph(w, h, rows)           --- собрать глиф, дополнив/обрезав строки до h
gl(w, h, rows)                --- конструктор без нормализации
```

### Набор глифов

```maude
sort GSet .
op gsnil : -> GSet [ctor] .
op gscons : Nat Glyph GSet -> GSet [ctor] .   --- список, свежие сверху

gsAdd(S, code, G)      --- добавить глиф; коды вне 0..255 (ENCODING -1) отбрасываются
gsSize(S)              --- размер набора
gsHas(S, code)         --- есть ли код
gsFind(S, code)        --- глиф по коду; если кода нет — пустой 8×8
```

### Разбор BDF

Текстовый формат Adobe BDF: записи `ENCODING`, `BBX`, `BITMAP` … `ENDCHAR`.
Ширина берётся из `BBX`, из строк `BITMAP` читается первый байт
(старшие 8 пикселей); строки с `CR` на конце обрезаются.

```maude
bdfParse("...текст BDF...")   --- String → GSet
```

Обход позиционный (`lineAt` / `lnNext`, сорт `Ln`): на каждой строке
`substr` копирует только саму строку, а не хвост файла, поэтому разбор
большого BDF линеен. Проверено на `spleen-8x16.bdf` (157 КБ) — 2.8 с
против 78 с у наивной реализации.

Служебные функции разбора (полезны для отладки и тестов):
`trimCR`, `leadNum`, `encVal`, `bbxW`, `bbxH`, `isHexLine`, `lineByte`,
`bdfStep`, `bdfGo`, `bst`.

### Сырые шрифты

```maude
rawGlyphs(bytes, width, height, firstCode, count)
    --- сырой 1bpp-блок: по одному байту на строку (width ≤ 8),
    --- глифы идут подряд, коды с firstCode
psf1Glyphs(bytes)
    --- PSF1: заголовок 0x36 0x04, байт 2 — режим, байт 3 — размер символа
    --- в байтах, далее глифы; распознаётся 256 глифов (по 8×size)
```

Форматы `.F##` (VGA/CGA BIOS, 256 глифов × H байт) читаются через
`rawGlyphs`, PSF1 — через `psf1Glyphs`. Оба возвращают `GSet`.

### Адаптация под стиль нативных шрифтов

Нативные шрифты Game Boy: 8×8, 1 бит, без сглаживания, буквы прижаты
к базовой линии, строчные и заглавные различаются по высоте. Функции:

```maude
glTrim(G)          --- убрать пустые строки сверху и снизу
glFitTop(G)        --- оставить верхние 8 строк
glCenter(G)        --- отрисованные строки по центру поля 8×8
glTop(G)           --- отрисованные строки к верху поля 8×8
glBold(G)          --- утолщение на 1 пиксель вправо: row | (row >> 1)
glAdapt(G, mode)   --- один из режимов ниже
gsAdapt(S, mode)   --- применить режим ко всему набору
```

| mode | что делает |
|------|------------|
| 0 | как есть, обрезка до 8×8 по верху |
| 1 | обрезка пустых строк и центровка в 8×8 |
| 2 | то же + жирный |
| 3 | как есть + жирный |
| 4 | обрезка пустых строк и прижатие к верху 8×8 |

Пример (глиф `!` из inline BDF fixture, режим 4):

```
...##...
...##...
...##...
...##...
...##...
........
...##...
........
```

### Рендер в тайлы

```maude
tile1FromGlyph(G)              --- 1bpp-тайл: 8 байт, по байту на строку
tile2FromGlyph(G, ink)         --- 2bpp-тайл GB: 16 байт, пары lo/hi
fontTiles(S, first, count, ink) --- блок 2bpp-тайлов по кодам first..first+count-1
fontTiles1(S, first, count)    --- блок 1bpp-тайлов
```

`ink` — номер цвета чернил 1..3 (фон всегда 0). Для каждой строки
сначала пишется lo-байт (бит 0 номера цвета), затем hi-байт (бит 1),
как в `gbc-gfx.maude`. 1bpp-вариант соответствует `gfx/font/font.1bpp`
из pokered.

### Вставка в ROM

```maude
insertFontTiles(ROM, tiles, bank, off)   --- записать блок по сдвигу off в банке
insertFontTilesAuto(ROM, tiles, bank)    --- в свободный хвост банка (freeStart)
fontPatch(tiles, bank, off, ptrOff)      --- скрипт Patch: данные + LE16-указатель
fontPatchAuto(ROM, tiles, bank, ptrOff)  --- то же, со свободным хвостом
```

`fontPatch` возвращает `PatchScript` из `gbc-romtext.maude`
(`patch(off, bytes, expect) ; patch(ptrOff, le16(ptrValueFor(bank, off)), eps)`),
поэтому его можно применить `applyScript`, проверить `scriptFits` /
`scriptStats` и объединять с другими правками. Если блок не помещается
в банк (`off + len > bankEnd(bank)` или `off < bankBase(bank)`),
`insertFontTiles` возвращает ROM без изменений.

### Карта символов и ASCII-арт

```maude
fontTbl(first, count)   --- строки "HH=X" для печатаемых кодов 32..126
glyphArt(G)             --- ASCII-арт: '#' — чернила, '.' — фон
gsArt(S, code)          --- арт глифа по коду
```

`fontTbl` даёт текст в формате `.tbl` (см. раздел 3), пригодный для
`parseTbl`.

### Поиск области шрифта (`gbc-font-scan.maude`)

`gbc-font-scan.maude` использует текст BDF и nearest-neighbor классификатор:
BDF-глифы приводятся к 8×8 маскам, а тайлы ROM сравниваются по различающимся
пикселям. Совпадения, score которых не ниже `Threshold`, объединяются в области по
соседним 16-байтным тайлам. Пустые глифы и пустые тайлы исключаются.

```maude
load gbc-font-scan.maude .
reduce fontScan(rom, bdfText, 0, gbLen(rom), 16, 90, 4, 0) .
reduce fontScanImage(image, bdfText, 0, gbImageLen(image), 16, 90, 4, 0) .
```

Аргументы: `Start`, `Limit` (байты), `Stride` (обычно 16), `Threshold`
(0–100), `MinTiles`, `Mode` адаптации BDF. Результат — `FontRegionList`;
отдельные Matches и TSV-отчёт доступны через `fontScanMatches`,
`fontScanMatchesImage`, `fontScanReport` и `fontScanReportImage`.
Это bounded candidate search, а не доказательство игрового формата шрифта.
Подробности: [docs/font-scan.md](docs/font-scan.md).

### Обратная трассировка строк и `strings.tsv`

`gbc-string-scan.maude` принимает известные `FontRegionList`/`FontMatchList`,
явный bounded `SM83Code` или CFG-entry/budget input, `.tbl`/профиль и схему
указателя. Он рассматривает direct `d16` и fall-through `a16` operands, разрешает
их через `DPointer`, проверяет полноту записи и использует декодированный текст
с BDF как heuristic evidence, сохраняя unknown bytes в виде `<hh>`. Записи,
пересекающие известную область шрифта, исключаются. Вывод использует те же
`tsvHeader`/`drowTsv`, что и `gbc-dump.maude`.

```maude
load gbc-string-scan.maude .
reduce traceCfgStringsFontTbl(rom, entries, 512, dptrBankLE(1, 2),
  tblText, dTerminated(dterm(p(0), dtermNil), 256), dtransNil,
  bdfText, matches, regions, true) .
```

Для строгих фиксированных записей доступен `dFixedRecord`: он возвращает
`dfixedOk` с raw-байтами и decoded text либо `dfixedBad` с причиной
`invalid-length`/`truncated`. Записи с header/font selector описываются через
`dPrefixed(prefix, bodyFormat)`: prefix входит в raw length, но не в decoded
text. `dRecordAt(rom, start, stop, ...)` строго проверяет запись внутри
полуинтервала `[start, stop)` и не читает terminator за его границей.

Для линейного поиска кандидатов без materialization всего ROM в виде `GBStr`
добавлен `gbc-image-text.maude`. Он принимает компактный `GBImage`, полуинтервал
`[start, start + limit)`, budget окна `maxBytes`, hard budget итераций scan
`maxSteps` (candidate offsets) и hard budget выведенных строк `maxRows`. Перед чтением окна проверяется literal anchor из `.tbl`; для
`dPrefixed` anchor начинается после prefix, но strict completeness включает header.
Все game-specific assumptions по-прежнему задаются `DProfile`, `FontCodeList`
и `FontRegionList`:

```maude
load gbc-image-text.maude .
reduce gbImageScan(image, 0x8000, 0x4000, 256, 4096,
  profile, codes, regions, false, 128) .
reduce gbImageRecordAt(image, 0x8000, 0x4000, candidateAddress, 256,
  profileTable(profile), profileFormat(profile), dtransNil) .
```

Пустые skipped steps не расходуют `maxRows`; `maxSteps` отдельно ограничивает
число итераций scan. Нулевой budget возвращает только TSV header. `gbImageRecordAt` отделяет `incomplete`, `empty-region` и
`invalid-format`. Linear anchored scan всё равно может находить graphic или
code-подобные sequences, поэтому результат остаётся candidate list, не
validated extraction.

Для таблиц с несколькими указателями в fixed-size группах добавлены
`dumpPointersStrided` и `tracePointerTableStringsStrided`: явно задаются
`firstGroup`, `groupCount`, `slot` и `stride`. Схема указателя может быть
absolute, base-relative, bank-relative или split; исходный адрес pointer field
и физический/CPU/bank адрес target сохраняются отдельно. Для диагностики
указателей также доступны `daddrFromFile`, `daddrFromCpu`, `daddrFromPtr` и
`traceCodeAddressTsv`.

Это bounded candidate tracing, а не полный register dataflow или доказательство
каждой строки. Для реального дампа нужны ROM, BDF, `.tbl`, области шрифта и
банк/указатели; synthetic fixtures не являются game-specific `strings.tsv`.
Подробности: [docs/string-scan.md](docs/string-scan.md).

### Образцы шрифтов

Внешние BDF/PSF/raw-файлы шрифтов не входят в репозиторий. Модуль
`gbc-font.maude` принимает данные, переданные вызывающим кодом; regression
fixtures используют небольшой BDF, заданный inline в `tests/toolkit-tests.maude`.

### Сверка с внешними эталонами

Внешние шрифтовые образцы и результаты их сверки намеренно не хранятся в
репозитории. При необходимости такую сверку следует запускать с локальным
входным файлом и независимым эталоном.
* `tile2FromGlyph(G, ink)` для `ink = 1, 2, 3` даёт номера цветов
  1, 2, 3 при чтении через `tilePixel` из `gbc-gfx.maude`.

### Известное ограничение: терминаторы и MTE

`gbc-text.maude` / `gbc-romtext.maude` (разделы 3–4) описывают
терминатор строки как **один байт** из списка (`decodeUntil`,
`readPtrString`) и таблицу как «один байт = одна запись». Для многих
ромхаков это верно, но не универсально:

* терминатор может быть последовательностью байт (2 и более);
* строка может кончаться по исчерпанию бюджета/фиксированной длины;
* управляющие коды (`0x4F` — перенос строки в pokered и т. п.) частью
  имеют операнд — следующий байт или слово, — и его нельзя декодировать
  как символ;
* MTE (multi-tile encoding): один байт разворачивается в 2–4 символа
  (в `.tbl` это многобайтовые ключи).

Это ограничение актуально для `gbc-text`/`gbc-romtext`, а не для
`gbc-font`. Для `gbc-dump` модель «терминатор = список байтовых
последовательностей + предел длины» уже реализована; старое
`gbc-text`/`gbc-romtext` по-прежнему ограничено одним байтом. Текущее
поведение зафиксировано в шапке `gbc-romtext.maude` и в этом разделе, чтобы
не создавать ложного впечатления универсальности.

---

## 6. Сквозной сценарий

```maude
load gbc-patch.maude .

*** ROM из 32 КБ с заголовком
op rom : -> GBStr .
eq rom = replace(replace(zeros(32768), 308, 15, gb("MYGAME") ∙ zeros(9)),
                 323, 1, p(192)) .

*** 1. меняем заголовок, вставляем строку, пересчитываем суммы
op rom2 : -> GBStr .
eq rom2 = fixChecksums(
            insertStringAuto(rom, 16, 1, encode("NEW TEXT", asciiTable), p(0))) .

*** 2. проверяем
reduce gbTitle(rom2) .                     --- "MYGAME"
reduce platform(rom2) .                    --- "CGB-only"
reduce hdrChecksumOk(rom2) .               --- true
reduce globalChecksumOk(rom2) .            --- true
reduce readPtrString(rom2, 16, 1, asciiTable, (0)) .   --- "NEW TEXT"

*** 3. делаем патч и проверяем обратимость
reduce ipsApply(rom2, ipsMake(diffRom(rom2, rom))) == rom .   --- true

*** 3а. то же через UPS и BPS
reduce upsApply(rom2, upsMake(rom2, rom)) == rom .            --- true
reduce bpsApply(rom2, bpsMake(rom2, rom, gb("meta"))) == rom .--- true
reduce patchApply(rom2, upsMake(rom2, rom)) == rom .          --- true

*** 4. графика и музыка
reduce tileArt(parseHex("80 00 40 00 20 00 10 00 08 00 04 00 02 00 01 00"), 2) .
reduce dump(midiFile(parseHex("01 13 40 01 14 86 02 3c 00 00 00"))) .
```

---

## 7. Замечания по реализации (полезно знать)

Опыт написания на Maude, который стоит учитывать при расширении:

1. **Объявляйте все переменные до первого использования.** Иначе правило
   молча отбрасывается (`bad token ...`).
2. **`if ... then ... else ... fi`** в Maude 3.5.1 парсится с некоторыми
   ограничениями: многострочные ветви с `+`/`-` на границе строк лучше
   оборачивать в скобки либо класть `then`/`else` в конец строки условия.
3. **`Nat - Nat` частично.** Используйте `sd(a, b)` или модульную арифметику.
4. **`from`, `in`, `let`, `sort`, `to`, `else`** — зарезервированные слова
   (в коде используются `occurs`, `slice`, `parseHexAux` и т.п.).
5. **В комментариях `***`** избегайте конструкций вида `(слово)` в начале
   строки, `->` после `***` с чем-то перед ним, и лишних двойных кавычек:
   короткий комментарий `*** ...` с `()` может «съесть» следующий токен.
6. **Один модуль `fmod` — только в одном месте.** `fmod X is ... endfm` нельзя
   «дополнять» вторым блоком. Все уравнения для модуля должны быть внутри
   одного блока.
7. **Стек.** См. `ulimit -s unlimited` выше.

---

## Статус

* `tests/toolkit-tests.maude` содержит 626 `search` и 626 `vu-narrow`
  obligations — всего 1252 proof witnesses. `tests/transition-proof-tests.maude`
  содержит 59 `search` и 58 `vu-narrow` bounded transition obligations —
  всего 117 witnesses. `tests/opcode-coverage-tests.maude` содержит 409
  `search` и 409 `vu-narrow` obligations: 20 inventory checks и 399
  exhaustive generic-base/CB opcode witnesses. `tests/rom-image-tests.maude`
  добавляет 20 `search` и 20 `vu-narrow` compact-image/header/CFG/report/font-scan/string-scan/fixed-record/provenance checks.
  `tests/rom-file-tests.maude` проверяет native FILE loader для `.gb`/`.gbc`,
  короткий EOF, 65,537-байтовый multi-chunk input, open/read errors и
  image-backed CFG.
  Counterexample suite содержит 3 ожидаемых `No solution`. В последней полной
  проверке warnings и fatal errors — 0.
* Базовые, банковые, текстовые, patch, graphics, music, font, SM83/CFG,
  compact-image и transition modules загружаются в проверенном workflow;
  transition layer остаётся отдельной частичной `mod`/`rl` моделью.
* Независимый `tests/tetris-header.sh` для внешнего Tetris DX ROM проходит все
  24 header/full-image/2bpp reachability proof witnesses (12 with each
  concrete `search` and `vu-narrow`).
* SM83 base/CB decoder, explicit-entry bounded CFG, xrefs и bank-aware
  fixed-window mapping реализованы. Bounded CPU/MBC1 foundation теперь также
  существует, но полная реализация SM83/MBC/hardware во времени,
  value-analysis, scalable full-ROM CFG и code/data classification намеренно
  не заявляются.
* Сверено с настоящим Flips (IPS/UPS/BPS), `mido` (MIDI),
  PIL 13.0.0 (шрифты: BDF → тайлы 2bpp побитово).
* Не реализовано (осознанно, вне текущего объёма): полный SM83 rewrite
  execution, cycle-accurate CPU/GBC hardware, complete dynamic MBC1,
  full-ROM scalable CFG, indirect value analysis, automatic code/data
  separation, game-specific compression/text-engine recovery, complete audio
  engine modeling, многобайтовые терминаторы и MTE в `gbc-text`/`gbc-romtext`
  (см. [`TODO.md`](TODO.md) и «Известное ограничение» в разделе 5д).

### Ограничения интерпретации

Не используйте автоматический поиск свободного места для записи без
независимой разметки ROM: нулевые байты могут быть данными. Профили текста,
графики и музыки остаются явными и game-specific; наличие похожих байтовых
паттернов само по себе не выбирает профиль. CFG требует explicit seeds и
bounded ranges, а bank-2/3 linear sample не является доказанным кодом.

Smoke-тест полного образа Tetris DX:
`tests/tetris-header.sh /path/to/rom /path/to/maude` проверяет заголовок,
размер/банки, обе контрольные суммы и выбранный 2bpp-блок. Игровые строки
Tetris DX пока не декодированы: таблица символов/указателей не установлена;
ROM в репозитории не хранится.
