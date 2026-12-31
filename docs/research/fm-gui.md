# Аудит GUI-файловых менеджеров

Дата: 2026-12-31. Цель: снять «карту паритета» перед проектированием своего файлового менеджера для Blood (Linux, свой GPU/софт-рендер).
Метод: документация проектов, официальные хелпы, вики и обсуждения; без запуска приложений.

**Легенда:** ✅ — есть штатно; ⚠️ — частично, через плагин/расширение или с оговоркой; ❌ — нет; «—» — не проверено по источнику.

---

## 1. Матрица фич

### 1.1. Навигация, вид, поиск

| Менеджер | 2 пейна | Вкладки | Сайдбар | Крошки | Виды | Дерево | Превью | Поиск: имя | Поиск: контент |
|---|---|---|---|---|---|---|---|---|---|
| **Dolphin** | ✅ F3 | ✅ | ✅ места/диски/сеть | ✅ | иконки, детали, компакт | ✅ в «деталях» | ✅ миниатюры + инфопанель | ✅ | ✅ Baloo / простой |
| **Thunar** | ❌ | ✅ | ✅ | ✅ | иконки, список, компакт, детали | ✅ в «деталях» | ✅ Tumbler | ✅ | ❌ (Catfish отдельно) |
| **Nautilus (GNOME Files)** | ❌ | ✅ | ✅ | ✅ | сетка, список | ❌ | ✅ Sushi (Space) | ✅ | ✅ Tracker, «полный текст» |
| **Nemo** | ✅ F3 | ✅ | ✅ | ✅ | иконки, список, компакт | ❌ | ✅ + Space-превью (плагин) | ✅ regex | ❌ |
| **Caja** | ❌ | ✅ | ✅ места/дерево/история/заметки/эмблемы | ✅ | иконки, список, компакт | ✅ в сайдбаре | ✅ миниатюры + аудио | ✅ | ❌ |
| **PCManFM-Qt** | ✅ F6 | ✅ | ✅ места/дерево | ✅ | иконки, миниатюры, компакт, детали | ⚠️ | ✅ миниатюры | ✅ regex | ❌ |
| **Total Commander** | ✅ | ✅ | ✅ дерево/диски | ⚠️ кнопки дисков | краткий, полный, миниатюры, колонки | ✅ | ✅ Quick View, F3 | ✅ | ✅ Alt+F7, вкл. архивы |
| **Double Commander** | ✅ | ✅ | ✅ дерево | ✅ | краткий, полный, колонки, миниатюры | ✅ | ✅ F3 hex/бинарный/текст | ✅ | ✅ полнотекст |
| **Far Manager** | ✅ | ❌ экраны F12 | ✅ панель дерева | ❌ | колонки, настраиваемые | ✅ | ✅ Quick View / F3 | ✅ | ⚠️ плагины |
| **fman** | ✅ | ❌ | ❌ | ✅ путь | список | ❌ | ❌ | ⚠️ Ctrl+P = переход | ❌ |
| **Directory Opus** | ✅ | ✅ на дисплей | ✅ дерево + viewer + utility | ✅ | list/details/tiles/thumbnails | ✅ | ✅ Viewer pane + плагины | ✅ | ✅ Windows Search / Everything |
| **Finder** | ❌ | ✅ | ✅ | ✅ path bar | иконки, список, колонки, галерея | ❌ | ✅ Quick Look (Space) | ✅ | ✅ Spotlight |
| **Windows Explorer** | ❌ | ✅ | ✅ навигация | ✅ | значки, список, таблица, плитки | ✅ нав. панель | ✅ preview pane Alt+P | ✅ | ✅ Windows Search |
| **Krusader** | ✅ | ✅ | ✅ дерево | ⚠️ панель пути | краткий, полный, колонки, миниатюры | ✅ | ✅ F3 + Quick View | ✅ | ✅ KruSearcher, архивы/remote |

### 1.2. Операции и состояние

| Менеджер | Масс. переименование | Конфликт | Apply to all | Очередь | Пауза | Undo | Архивы как папки | Права/chmod | Симлинки |
|---|---|---|---|---|---|---|---|---|---|
| **Dolphin** | ✅ `#` + batch-диалог | ✅ вердикты дата/размер/hash | ✅ | ✅ KIO jobs | ✅ | ✅ последняя (+redo с KF 6.17) | ✅ KIO/Ark | ✅ | ✅ |
| **Thunar** | ✅ Bulk Renamer | ✅ replace/skip/rename | ✅ | ⚠️ один диалог | ✅ | ✅ с 4.18, 10 операций | ⚠️ archive-plugin (распаковка) | ✅ | ⚠️ |
| **Nautilus** | ✅ шаблон / найти-заменить / номер | ✅ | ✅ | ⚠️ фоновые операции | ❌ | ✅ один уровень | ❌ File Roller | ✅ | ✅ |
| **Nemo** | ✅ найти/заменить, `%n`; внешняя команда | ✅ | ✅ | ⚠️ | ✅ | ✅ undo/redo | ❌ плагин | ✅ | ✅ |
| **Caja** | ❌ | ✅ | ⚠️ | ⚠️ | ⚠️ | ❌ | ⚠️ Engrampa | ✅ | ✅ |
| **PCManFM-Qt** | ✅ замена строк | ✅ | ⚠️ | ⚠️ | ⚠️ | ❌ | ❌ Ark | ✅ | ✅ |
| **Total Commander** | ✅ Ctrl+M | ✅ + auto-rename/older | ✅ | ✅ фоновый менеджер | ✅ | ⚠️ только multi-rename | ✅ | ❌ ACL | ⚠️ .lnk |
| **Double Commander** | ✅ | ✅ | ✅ | ✅ фоновые | ✅ | ❌ | ✅ | ⚠️ | ✅ |
| **Far Manager** | ⚠️ плагин | ✅ | ✅ | ❌ | ⚠️ | ❌ | ✅ плагин | ❌ | ✅ Alt+F6 |
| **fman** | ⚠️/❌ | ✅ базовый | ⚠️ | ⚠️ | ⚠️ | ❌ | ❌ | ❌ | ❌ |
| **Directory Opus** | ✅ макросы/regex | ✅ + keep both | ✅ | ✅ очередь | ✅ | ⚠️ | ✅ | ⚠️ FTP chmod / ACL через свойства | ✅ |
| **Finder** | ❌ | ✅ replace/stop/keep both | ✅ | ⚠️ | ❌ | ✅ один уровень | ❌ | ✅ Get Info | ⚠️ alias |
| **Windows Explorer** | ❌ | ✅ compare info | ✅ | ✅ общий диалог | ✅ | ✅ последняя | ✅ 24H2: zip/rar/7z/tar | ✅ Security tab | ⚠️ .lnk |
| **Krusader** | ✅ KRename | ✅ | ✅ | ✅ очередь | ✅ | ❌ | ✅ krarc | ✅ | ✅ |

### 1.3. Аналитика, сравнение, сеть, расширяемость

| Менеджер | Размер папок | Хеши | Дубликаты | Сравн. файлов | Сравн. папок | Sync | FTP/SFTP | SMB/WebDAV/MTP | Плагины | Терминал |
|---|---|---|---|---|---|---|---|---|---|---|
| **Dolphin** | ✅ статус/свойства | ✅ Checksums tab | ❌ | ❌ | ❌ | ❌ | ✅ KIO | ✅ | ✅ service menus, KIO | ✅ F4 |
| **Thunar** | ✅ свойства | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ gvfs | ✅ | ✅ UCA/плагины | ⚠️ UCA |
| **Nautilus** | ✅ свойства | ⚠️ digest? | ❌ | ❌ | ❌ | ❌ | ✅ gvfs | ✅ | ✅ расширения | ⚠️ |
| **Nemo** | ✅ свойства | ❌ | ❌ | ⚠️ nemo-compare | ❌ | ❌ | ✅ gvfs | ✅ | ✅ actions/плагины | ✅ F4 |
| **Caja** | ✅ свойства | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ gvfs | ✅ | ✅ расширения/скрипты | ⚠️ расширение |
| **PCManFM-Qt** | ✅ статус/свойства | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ gvfs | ✅ | ⚠️ | ✅ |
| **Total Commander** | ✅ Space | ✅ | ✅ | ✅ compare by content | ✅ Sync dirs | ✅ | ✅ FTP + плагины | ✅ WFX | ✅ 4 типа | ❌ cmdline |
| **Double Commander** | ✅ | ⚠️ | ❌ | ✅ | ✅ | ✅ | ✅ плагины | ✅ | ✅ 5 типов | ⚠️ cmdline |
| **Far Manager** | ⚠️ | ⚠️ плагин | ⚠️ плагин | ⚠️ | ⚠️ плагин | ⚠️ плагин | ✅ плагины | ✅ плагины | ✅ | сам консоль |
| **fman** | ⚠️ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ Python | ✅ F9 |
| **Directory Opus** | ✅ | ⚠️ | ✅ | ✅ | ✅ Sync | ✅ | ✅ FTP | ✅ | ✅ viewer/скрипты | ⚠️ |
| **Finder** | ✅ Get Info | ❌ | ❌ | ❌ | ❌ | ❌ | ⚠️ ftp:// | ✅ SMB/WebDAV | ✅ Quick Actions/расширения | ⚠️ Services |
| **Windows Explorer** | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ SMB/WebDAV/MTP | ✅ shell extensions | ✅ «Открыть в терминале» |
| **Krusader** | ✅ | ✅ md5/sha/… | ❌ | ✅ diff | ✅ | ✅ | ✅ KIO | ✅ | ✅ UserActions | ✅ F9 |

### 1.4. Что сразу видно

- **Две школы.** «Командиры» (TC, DC, Far, Krusader, fman, отчасти DOpus): два пейна, F-клавиши, очередь, синхронизация, сравнение, архивы. «Десктопные» (Nautilus, Nemo, Caja, Thunar, PCManFM-Qt, Finder, Explorer): один пейн (у Nemo/PCManFM-Qt — опциональный сплит), Ctrl-шорткаты, превью, теги, интеграция с рабочим столом.
- **Полного паритета нет ни у кого.** Dolphin ближе всех к «десктоп + командир» (сплит, undo, конфликт с вердиктами, хеши, теги), но без sync/сравнения папок/дубликатов. TC — максимум операций, но без undo, превью-панели в современном виде и с Windows-пропиской.
- **Слабые места массовых менеджеров:** Nautilus — нет паузы/скорости/ETA, один уровень undo, нет вкладок-сплита; Caja/PCManFM-Qt — нет undo и продвинутого конфликта; Thunar — нет сплита, поиск только по имени; Finder — нет сплита, bulk rename, архивоз-как-папок, паузы; Explorer — нет сплита, размера папок, хешей, дубликатов, bulk rename.
- **Сильные неочевидные фичи:** Dolphin — Checksums tab и вердикты конфликта (дата → размер → hash); Thunar — undo/redo с 4.18 и проверка контрольных сумм после копирования; Nemo — пауза/возобновление и regex в поиске; Krusader — KRename, сравнение по содержимому, sync; DOpus — очередь копий, теги/рейтинги, viewer-плагины; Windows — «Skip N files with same date and size», keep both, пауза каждой операции.

---

## 2. Детали паритета

### 2.1. Два пейна и вкладки

- **Dolphin:** F3 включает сплит; Shift+F5/F6 — копировать/переместить выделенное в соседний пейн; Ctrl+F3 — фокус в другой пейн; Ctrl+Shift+F3 — разнести пейны в отдельные вкладки; Shift+F3 — «вытолкнуть» пейн в окно; Ctrl+Shift+T — вернуть закрытую вкладку [S1][S2].
- **Nemo:** F3 — сплит, drag&drop между пейнами; вкладки Ctrl+T/Ctrl+W/Ctrl+Shift+T [S26][S27].
- **PCManFM-Qt:** F6 — сплит, Tab переключает пейны; вкладки перетаскиваются, отцепляются в окно, у каждой свой forward/back [S30].
- **DOpus:** Lister = один или два file display, у каждого свои вкладки; дерево на дисплей или общее; «source/destination» вместо clipboard-схемы [S15][S16][S17].
- **TC/DC/Far/Krusader:** два пейна — основа; вкладки у TC/DC/Krusader, у Far — «экраны» F12 вместо вкладок [S4][S6][S11][S12].
- **fman:** два пейна всегда, вкладок нет; Tab переключает стороны, Backspace — вверх [S13][S14].
- **Nautilus/Caja/Finder/Explorer:** сплита нет; вкладки есть у всех (Explorer — с 22H2), у Nautilus вкладка открывается middle-click/контекстом.

**Вывод:** сплит — не «две колонки», а два независимых вида с общим состоянием (фокус, режим вида, история). Вкладки и сплит должны сосуществовать (Dolphin: сплит → вкладки; DOpus: вкладки внутри каждого пейна).

### 2.2. Боковая панель (места / диски / сеть)

- **Dolphin:** «Places» = закладки + тома + сеть + недавние; интеграция с Kickoff; можно добавлять текущую папку (File → Add to Places) [S1][S3].
- **Thunar:** секции Places/Devices/Network, съёмные носители с eject; дерево в detailed view [S19][S20].
- **Nautilus/Nemo/Caja:** Places + закладки + Trash + сеть; у Caja — ещё History/Notes/Emblems [S28].
- **PCManFM-Qt:** Places или Directory Tree на выбор; eject съёмных, внутреннее монтирование [S31].
- **Krusader:** дерево + кнопки дисков + закладки; **TC:** tree panel + drive bar; **DOpus:** folder tree + favorites.
- **Finder:** sidebar (Favorites, iCloud, Locations, Tags); **Explorer:** Quick access + This PC + Network + Gallery.

**Вывод:** сайдбар должен быть «живым»: монтирование/извлечение без выхода в терминал, сеть как первоклассный раздел, закладки с редактированием, счётчики/индикаторы свободного места.

### 2.3. Хлебные крошки

- Dolphin/Thunar/Nautilus/Nemo/Caja/PCManFM-Qt: pathbar с кликабельными сегментами; Ctrl+L (или правый клик по «пустому» месту pathbar) переключает в редактируемую строку [S1][S20][S31].
- Windows Explorer: breadcrumb + отдельная адресная строка; Alt+D/Ctrl+L — фокус.
- Finder: Path Bar внизу (View → Show Path Bar), плюс колонки как альтернатива.
- TC/DC/Far/Krusader: панель пути/командная строка, «крошки» не канон; Krusader — Quick Navigation в location toolbar [S4].
- fman: путь строкой, без крошек.

**Вывод:** обязательны оба режима: крошки (клик = переход) и редактируемая строка (вставка пути, ~, env-переменные, ssh://). Переключение — по клику на свободное место и по Ctrl+L; путь должен быть копируемым.

### 2.4. Миниатюры и превью

| Тип | Кто умеет |
|---|---|
| Изображения | все, кроме fman; Dolphin/Thunar/Nemo/Caja/PCManFM-Qt — через thumbnailer-бэкенды (Tumbler, glycin, gdk-pixbuf) |
| PDF | Finder Quick Look, Nautilus (Sushi), Dolphin (через плагин/Okular), Windows (preview pane, если установлен PDF-обработчик), DOpus (ActiveX-плагин), TC (WLX pdfview) |
| Видео | Finder Quick Look, Windows preview pane (кодеки), Dolphin (ffmpegthumbs), Nautilus (Sushi), DOpus (native), TC (Quick View) |
| Текст | Finder Quick Look, Nautilus Sushi, Dolphin info panel, TC F3 Lister, DOpus viewer, Windows preview pane (для .txt) |
| 3D/шрифты/архивы | Finder Quick Look (3D, шрифты), Windows preview (шрифты), DOpus viewer-плагины |

- **Space-превью** — это отдельный UX-паттерн: Finder Quick Look (плюс разметка/подпись/обрезка прямо в превью) [S33][S34]; Nautilus — Sushi; Nemo — плагин `nemo-preview` [S27].
- **Dolphin:** миниатюры в видах + «Information» panel с крупным превью, рейтингом, тегами, комментарием [S1].
- **DOpus:** Viewer pane + плагины, включая Office/PDF через ActiveX [S16].
- **TC:** Quick View (Ctrl+Q) и Lister (F3); Lister грузит только видимое — открывает огромные файлы мгновенно [S8].
- **Thunar:** Tumbler; превью аудио/картинок; видео — по мере поддержки.
- **fman:** встроенного превью нет (только плагины).

**Вывод:** превью должно быть асинхронным (не блокировать список), кешируемым (по mtime+size), с плейсхолдером и отменой при быстром скролле; Space — превью, а не «выделить» (см. коллизию с Dolphin).

### 2.5. Список vs иконки vs колонки vs дерево

- **Dolphin:** 3 режима (Icons, Details, Compact), режим запоминается для каждой папки; в Details — раскрываемое дерево [S1][S3].
- **Thunar:** Icons, List, Compact, Details (с деревом) [S20].
- **Nautilus:** Grid и List; колонок и дерева нет — сознательный минимализм.
- **Nemo:** Icons, List, Compact (наследие Nautilus 3.4) [S26].
- **Caja:** Icons, List, Compact; spatial mode (папка = окно) vs browser mode [S28].
- **PCManFM-Qt:** Icon, Thumbnail, Compact, Detailed list; у папки можно «заморозить» свои настройки вида [S30].
- **Finder:** Icon, List, Column, Gallery — колоночный вид как «дерево без дерева»; Gallery — большое превью + плёнка [S34].
- **Explorer:** значки, список, таблица, плитки; Details pane + preview pane.
- **TC/DC/Far/Krusader:** Brief/Full/Columns/Thumbnails; настраиваемые колонки (TC — WDX-поля, DC — custom columns) [S6][S8].
- **DOpus:** details/list/tiles/thumbnails + группировка/сортировка/фильтр [S15].
- **fman:** только список.

**Вывод:** «режим вида» — это набор независимых осей: представление (иконки/список/колонки), состав колонок, сортировка/группировка, размер миниатюр, «дерево в списке». Нужно хранить это per-folder (Dolphin, PCManFM-Qt) и уметь сбрасывать глобально.

### 2.6. Массовое переименование

| Менеджер | Счётчик | Найти/заменить | Regex | Метаданные/дата | Превью | Отмена |
|---|---|---|---|---|---|---|
| **Dolphin** | ✅ `#` → 1,2,3 | ✅ batch-диалог | ✅ | ✅ (дата и др.) | ✅ | ✅ |
| **Thunar** | ✅ | ✅ | ❌ | ❌ | ✅ | ⚠️ |
| **Nautilus** | ✅ 01/001 | ✅ | ❌ | ⚠️ метаданные | ✅ | ✅ undo rename |
| **Nemo** | ✅ `%n` | ✅ | ⚠️ | ❌ | ✅ | ✅ undo |
| **PCManFM-Qt** | ✅ | ✅ замена строк | ❌ | ❌ | ⚠️ | ❌ |
| **TC** | ✅ `[C]` | ✅ + regex | ✅ | ✅ EXIF/дата/размер/папка | ✅ | ✅ undo multi-rename |
| **DC** | ✅ | ✅ | ✅ | ⚠️ | ✅ | ❌ |
| **Krusader** | ✅ KRename | ✅ | ✅ | ✅ | ✅ | ❌ |
| **DOpus** | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Far** | ⚠️ плагин | ⚠️ | ⚠️ | ⚠️ | ⚠️ | ❌ |
| **fman** | ⚠️/❌ | ⚠️ | ❌ | ❌ | ❌ | ❌ |
| **Finder** | ❌ | ❌ | ❌ | ❌ | — | — |
| **Explorer** | ❌ (PowerRename) | ❌ | ❌ | ❌ | — | — |

Детали:
- **Dolphin:** F2 при нескольких файлах открывает batch rename; `#` заменяется на последовательный номер; если расширения разные — можно не указывать `#`, расширения сохраняются [S1]. В KDE batch-диалоге есть Find/Replace, нумерация, дата, регистр.
- **Thunar Bulk Renamer:** Insert/Overwrite, Numbering, Remove Characters, Search & Replace, смена регистра; живой preview колонки «New Name»; расширяется плагинами; запускается как `Thunar -B` [S18].
- **Nautilus:** два режима — «Rename using a template» (теги `[Original filename]`, нумерация 01/001, метаданные) и «Find and replace text»; preview; undo rename по Ctrl+Z [S23].
- **Nemo:** встроенный batch-диалог (Find/Replace, `%n`), либо внешняя команда в настройках (часто `thunar --bulk-rename` или gprename) [S26].
- **TC:** Ctrl+M, поля `[N]`, `[E]`, `[C]`, `[T1..T4]` (даты, EXIF), `[X]` (буфер), regex, превью, «undo» после закрытия [S8][S9].
- **Krusader:** KRename — отдельный мощный инструмент (шаблоны, regex, счётчики, метаданные).
- **DOpus:** batch rename с макросами/регулярками, превью и отменой [S15].
- **Windows/Finder:** штатно нет; PowerToys PowerRename / Shortcuts-Automator.

**Вывод:** минимум — шаблон с нумерацией + find/replace + живой preview + отмена. Максимум — regex, дата/EXIF, вставка имени родительской папки, счётчик с ведущими нулями, «применить к расширению отдельно».

### 2.7. Диалог конфликта

| Менеджер | Варианты | Apply all | Что сравнивает | Авто-имя | Докачка |
|---|---|---|---|---|---|
| **Dolphin** | Rename / Skip / Overwrite / Cancel | ✅ | дата → размер → hash; вердикт «идентичны/различаются» | ⚠️ | ✅ .part resume |
| **TC** | Overwrite / Skip / Rename / Overwrite all / Skip all / Auto-rename / Rename older target, skip newer / Overwrite all older | ✅ | размер/дата, опции | ✅ `(1)`, `(2)` | ✅ FTP/HTTP |
| **DC** | Overwrite / Skip / Rename / All | ✅ | размер/дата | ✅ | ✅ |
| **Krusader** | Overwrite / Skip / Rename / Overwrite all / Skip all | ✅ | размер/дата | ❌ (по отзывам) | ⚠️ |
| **DOpus** | Replace / Skip / Rename / Keep both + правила | ✅ | дата/размер/содержимое | ✅ | ✅ |
| **Windows** | Replace / Skip / Compare info; «Skip N files with same date and size»; keep both | ✅ | дата/размер; сравнение колонками | ✅ `(2)` | ⚠️ |
| **Finder** | Replace / Stop / Keep both | ✅ | размер/дата | ✅ | ❌ |
| **Nautilus/Nemo/Caja/Thunar/PCManFM-Qt** | Replace / Skip / Rename (keep both) | ✅/⚠️ | размер/дата | ⚠️ | ❌ |
| **Far** | Overwrite / Skip / Rename / All | ✅ | — | ✅ | ⚠️ |

Детали:
- **Dolphin** — эталон: показывает имена, даты, размеры и вердикт (дата, размер, hash), кнопки Rename/Skip/Overwrite/Cancel, чекбокс «Apply to all». В обсуждениях KDE просят: (а) «применять ко всем» только к тому же типу конфликта (идентичные vs разные), (б) пресеты «Overwrite Older/Newer/Bigger/Smaller», (в) порядок кнопок и дефолт «Cancel» [S39][S40].
- **TC:** богатейший набор: overwrite/skip/all, ручной rename, auto-rename копируемого или целевого, «rename older target, skip newer», «overwrite all older and same age» [S44].
- **Windows:** при конфликте копирование не встаёт целиком — остальные файлы идут; «Compare info for both files» показывает две колонки (source/destination), bold для более нового/большего, чекбоксы «keep both» → `Report (2).docx`, мастер-чекбокс «применить ко всем» [S38].
- **Krusader:** в синхронизаторе есть «Confirm overwrites» с rename/skip/overwrite/skip all/overwrite all [S5].
- **Nautilus/Nemo/Thunar:** базовые replace/skip/rename, «apply to all» есть не везде и часто «слепой».

**Вывод:** диалог должен отвечать на вопрос «чем именно отличаются файлы», а не только «файл уже есть». Обязательны: дата/размер/hash-вердикт, «применить ко всем» с областью действия (этот тип конфликта / все), авто-переименование, keep both, отмена, «сравнить» (открыть diff/содержимое).

### 2.8. Очередь операций (пауза / прогресс / скорость / ETA)

| Менеджер | Очередь | Пауза | Скорость | ETA | Фон | Ошибки |
|---|---|---|---|---|---|---|
| **Dolphin** | ✅ KIO jobs | ✅ | ✅ график с Plasma 6.4 | ✅ | ✅ | ✅ |
| **TC** | ✅ фоновый менеджер | ✅ | ✅ | ✅ | ✅ | ✅ skip/retry |
| **DC** | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Krusader** | ✅ copy/move queue | ✅ | ⚠️ | ⚠️ | ✅ | ⚠️ |
| **DOpus** | ✅ очередь копий | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Windows** | ✅ общий диалог | ✅ на операцию | ✅ график | ✅ | ✅ | ⚠️ (ждёт ответа) |
| **Nemo** | ⚠️ | ✅ | ⚠️ | ⚠️ | ✅ | ⚠️ |
| **Thunar** | ⚠️ один диалог | ✅ | ⚠️ | ⚠️ | ✅ | ⚠️ |
| **Nautilus** | ⚠️ фоновые | ❌ | ❌ | ❌ | ✅ | ⚠️ |
| **Caja/PCManFM-Qt** | ⚠️ | ⚠️ | ❌ | ❌ | ⚠️ | ⚠️ |
| **Finder** | ⚠️ | ❌ | ⚠️ | ⚠️ | ✅ | ❌ |
| **Far** | ❌/⚠️ | ⚠️ | ❌ | ❌ | ❌ | ⚠️ |
| **fman** | ⚠️ | ⚠️ | ⚠️ | ⚠️ | ⚠️ | ❌ |

Детали:
- **Dolphin/KIO:** несколько job'ов, каждый с прогрессом; пауза/отмена; в Plasma 6.4 появился график скорости в деталях уведомления; KIO умеет resume для .part [S41][S42].
- **Windows:** все операции собираются в один диалог; «More details» — график, скорость, остаток; пауза отдельной операции, не всей очереди; при конфликте остальные файлы продолжают идти [S48][S38].
- **Nautilus:** прогресс — круговой индикатор в заголовке; паузы, скорости и ETA нет (запросы висят в issues), но операции продолжаются в фоне после закрытия окна и показываются уведомлением [S24].
- **Nemo:** пауза/возобновление копирования; прогресс в диалоге [S26].
- **TC:** отдельный фоновый менеджер копирования, FTP-докачка, «Skip/Retry».
- **Krusader:** очередь копирования/перемещения; синхронизатор с паузой и параллельными «квази-потоками» для FTP [S5].

**Вывод:** очередь — это не только «несколько прогресс-баров». Нужны: единый центр операций (иконка в статусбаре), пауза/возобновление на уровне job, скорость + ETA + график, «свернуть в фон», сохранение очереди при закрытии окна, обработка ошибок без остановки всей пачки (skip/skip all/retry), атомарные .part-файлы.

### 2.9. Undo / отмена операции

| Менеджер | Что отменяет | Глубина | Замечания |
|---|---|---|---|
| **Dolphin** | copy, move, rename, link, mkdir, trash, batch rename, put | последняя (+redo с KF 6.17) | KIO FileUndoManager; undo асинхронный [S41] |
| **Thunar** | move, rename, trash, link, create | 10 по умолчанию, настраивается | с 4.18; undo «create folder» может удалить чужие файлы — известный баг [S21][S22] |
| **Nautilus** | copy/move, rename, trash, create, link | 1 уровень | с 3.4; сознательно один уровень [S25] |
| **Nemo** | файловые операции | менеджер undo/redo | Ctrl+Z; есть баги с фокусом [S51] |
| **Finder** | move/rename/trash | 1 уровень | Cmd+Z |
| **Explorer** | rename/move/delete | последняя | Ctrl+Z |
| **TC** | multi-rename | после закрытия инструмента | остальные операции — нет |
| **DOpus** | ограниченно | — | в основном recycle bin |
| **Caja/PCManFM-Qt/Krusader/Far/DC/fman** | — | — | нет |

**Вывод:** undo — конкурентное преимущество, но и источник катастроф. Правила: (1) отменять только то, что сделал сам менеджер; (2) перед отменой проверять, что объект не изменён извне (mtime/hash/inode); (3) «undo copy» = удалить только созданные файлы, не трогая существовавшие; (4) «undo mkdir» = rmdir только если пусто (см. Thunar #1027); (5) после undo нельзя «переигрывать» вслепую — redo должен проверять состояние; (6) permanent delete не отменяется, но trash — да; (7) история должна инвалидироваться при внешних изменениях.

### 2.10. Корзина

- Все GUI-менеджеры умеют Move to Trash; Shift+Del — permanent.
- **Dolphin:** настройки Trash: автоудаление старше N дней, лимит в % диска, предупреждение/удаление самых старых/больших [S1].
- **Nautilus:** Trash в сайдбаре, восстановление, «Empty Trash»; на ФС без trash — немедленное удаление с предупреждением; отмена (Undo) — один уровень.
- **Windows:** Recycle Bin, «Restore all», размер по дискам.
- **Finder:** Trash, «Put Back», «Empty Trash».
- **TC/Far/DOpus/Krusader:** recycle bin / trash с подтверждением.
- **fman:** удаление в корзину ОС.

**Вывод:** корзина — обязательна; лимиты и автоочистка (Dolphin) — хороший «взрослый» штрих; важно различать «удалить навсегда» и «в корзину» в UI и в логах.

### 2.11. Drag & drop и copy/paste

- Все десктопные менеджеры: DnD внутри окна, между окнами/вкладками/пейнами, в другие приложения; модификаторы Ctrl (copy) / Shift (move) / Alt (link) — по-разному.
- **Dolphin:** DnD в другой пейн, в другое окно, в другое приложение; Shift+F5/F6 — без мыши [S1].
- **Krusader:** DnD из Konqueror в `.tar.gz`, в корзину, на рабочий стол [S4].
- **Far:** ограниченный DnD в консоли.
- **fman:** ставка на клавиатуру (F5/F6), DnD не главный сценарий.
- **Windows:** правый драг → «Copy here/Move here/Create shortcut here»; **Finder:** Cmd+C/V, drag с Option (copy) / Cmd (move).

**Вывод:** DnD должен работать между пейнами/вкладками/окнами и с внешними приложениями (text/uri-list), иметь явные модификаторы и «отменяемый» drag (Esc). Копипаст — независимый путь (буфер обмена файлами, а не только путями).

### 2.12. Архивы (zip/tar/7z) как папки

- **Dolphin:** через KIO/Ark — вход в архив как в папку, копирование из/в [S3].
- **Krusader:** krarc — ace, arj, bzip2, deb, gzip, iso, lha, rar, rpm, tar, zip, 7-zip; просмотр, распаковка, упаковка, тест; пароли для arj/ace/rar/zip [S4].
- **TC:** ZIP, ARJ, LZH, RAR, UC2, TAR, GZ, CAB, ACE + WCX-плагины (Total7zip и др.); вход по Ctrl+PgDn [S8].
- **DC:** ZIP, TAR.GZ, TGZ, LZMA, BZ2, RPM, CPIO, DEB, RAR; архивы как подкаталоги [S6][S7].
- **DOpus:** Zip, 7Zip, RAR, поддержка архивов как папок [S15].
- **Far:** плагин архивации (MultiArc/Arclite), стандартная поставка — расширяемая поддержка архивов [S11].
- **Windows 11 24H2:** ZIP, RAR, 7z, TAR нативно; зашифрованные архивы не поддерживаются [S36][S53].
- **Nautilus/Nemo/Thunar/Caja/PCManFM-Qt/Finder:** не «входят» в архив; открывают внешний архиватор (File Roller/Engrampa/Ark/Archive Utility).
- **fman:** нет.

**Вывод:** «архив как папка» — сильная фича для power-user'ов, но требует виртуальной ФС и аккуратной работы с путями/кодировками/паролями. Для MVP достаточно «Extract here / Extract to… / Compress…», вход в архив — P1.

### 2.13. Поиск

- **Dolphin:** Ctrl+F, поиск по имени или содержимому, «Simple search» (regex-семантика, без индекса) или «File Indexing» (Baloo: быстро, но только индексированные папки); фильтры: тип, дата, рейтинг, теги; сохранение поиска в Places; KFind для продвинутого [S1].
- **Nautilus:** поиск по имени + полнотекстовый (Tracker), фильтры по типу/дате; область поиска настраивается; поиск из Activities — через GNOME Search [S23].
- **Nemo:** имя + regex, без контента [S26].
- **Thunar:** имя (Ctrl+F); контент — через Catfish (плагин/отдельно).
- **Caja:** имя, сортировка; без контента.
- **PCManFM-Qt:** F3: маски имён, regex, подкаталоги, скрытые файлы, дополнительные места [S31].
- **TC:** Alt+F7: имя, содержимое, дата, размер, атрибуты, поиск в архивах, плагины; **DC:** полнотекстовый поиск; **Krusader:** KruSearcher — имя/содержимое, в архивах и на удалённых ФС, locate-бэкенд [S4].
- **DOpus:** Find (по критериям), интеграция с Windows Search и Everything (индекс).
- **Finder:** Spotlight (имя, содержимое, метаданные, теги), естественный язык; **Explorer:** Windows Search (имя/контент/дата/тип/размер), Home-поиск по облаку.
- **fman:** нет поиска по содержимому; Ctrl+P — быстрый переход по часто используемым папкам с нечётким матчингом [S13].

**Вывод:** нужны два уровня: (1) мгновенный фильтр текущей папки (type-to-search, без индекса, <50 мс); (2) глобальный поиск (имя + контент) с явным выбором «индекс/без индекса» и областью поиска. Индексатор — отдельный процесс, не блокирующий UI; фильтры по типу/дате/размеру; сохранённые поиски.

### 2.14. Закладки и теги

- **Dolphin:** Places + Baloo-теги, рейтинг (0–10), комментарии; хранятся в xattr (`user.baloo.rating`), индексируются Baloo; поиск по тегам/рейтингу [S45].
- **Finder:** цветные теги (Ctrl+1…7), Smart Folders, теги в сайдбаре и в поиске [S35].
- **DOpus:** color labels, status icons, star ratings, tags, descriptions; фильтр/сортировка/группировка по ним [S15].
- **Nautilus:** «Starred» (закладка-звезда), без тегов; **Nemo:** закладки; **Caja:** emblems + notes; **Thunar:** закладки; **PCManFM-Qt:** закладки; **Krusader:** bookmark manager; **TC:** hotlist + descript.ion (комментарии/описания).
- **Windows:** Quick access pins; «Tags» в свойствах файлов (для поддерживаемых типов), но не как универсальная система.

**Вывод:** теги — дорогая фича (нужен индекс и xattr/БД), но именно она отличает «современный» менеджер. Для MVP: закладки + «избранное»; теги — P2 с прозрачным хранением (xattr + fallback в sidecar-файл).

### 2.15. Права, владелец, chmod, симлинки

- **Krusader:** отдельный диалог прав: owner/group, numeric permissions ( octal ), рекурсивно; MIME-aware [S4].
- **Dolphin/Nautilus/Nemo/Thunar/PCManFM-Qt/Caja:** вкладка «Permissions» в свойствах (owner/group, rwx-чекбоксы, «применить к содержимому» у части).
- **Thunar:** вкладка Permissions + подсветка/цвета файлов [S50].
- **Windows:** Security tab (ACL), «Take ownership»; **Finder:** Get Info → Sharing & Permissions.
- **Симлинки:** Dolphin «Create New → Link to File», Nautilus/Nemo/Caja/PCManFM-Qt «Create Link», Krusader/DC/DOpus — создание ссылок, Far — Alt+F6 (hard/symbolic), Windows — .lnk + `mklink` в cmd, Finder — alias (не symlink).
- **TC:** ACL не редактирует (Windows-специфика), .lnk — да.

**Вывод:** chmod-диалог с octal-полем и чекбоксами, рекурсивное применение, показ владельца/группы, симлинк с показом цели и «перейти к цели» (Dolphin умеет highlight target).

### 2.16. Размеры папок, хеши, дубликаты

- **Размеры папок:** TC — Space на папке (мгновенно с Everything); Krusader — «Calculate occupied space» для файлов/папок/архивов/remote; DOpus — расчёт размеров папок; Thunar — в свойствах (сумма по подпапкам); Nautilus/Nemo/Caja/PCManFM-Qt — в свойствах; Dolphin — в строке состояния/свойствах; Windows Explorer — не показывает (кроме статуса «N items»); Finder — Get Info.
- **Хеши:** Dolphin — вкладка Checksums (MD5/SHA1/SHA256/…, вставка ожидаемой суммы и сравнение) [S43]; Krusader — создание/проверка md5, sha1, sha256/224/384/512, tiger, whirlpool, cfv, crc [S4]; TC — проверка контрольных сумм; Thunar 4.18 — опциональная проверка после копирования [S21]; Windows — `certutil`/PowerShell, не в UI; Finder — нет.
- **Дубликаты:** TC — поиск дубликатов по папкам; DOpus — Duplicate Files finder; Krusader — через синхронизатор; остальные — нет (PowerToys/сторонние).
- **Сравнение файлов:** TC — Compare by content (встроенный редактор сравнения); Krusader — diff через Kompare/KDiff3/xxdiff; DC — встроенное; DOpus — diff; Nemo — плагин nemo-compare (Meld); Windows — `fc`/`Compare-Object`; Finder — нет.
- **Сравнение папок / sync:** Krusader Synchronizer (рекурсия, follow symlinks, compare by content, ignore date, asymmetric, ignore case, фильтры, ручная правка задач, пауза, параллельные потоки для FTP) [S5]; TC Synchronize dirs; DC Synchronize directories; DOpus Synchronize (one-way/two-way, FTP); остальные — нет.

**Вывод:** размер папок — обязательная «медленная» операция, которую нельзя делать синхронно в UI-потоке; кешировать и показывать «—» до готовности. Хеши — P1 (проверка после копирования), дубликаты — P2 (через хеш + размер).

### 2.17. Сеть

| Менеджер | FTP | SFTP/SCP | SMB | WebDAV | MTP | Облака |
|---|---|---|---|---|---|---|
| **Dolphin** | ✅ KIO | ✅ | ✅ | ✅ | ✅ | ✅ Nextcloud-плагин, rclone KIO |
| **Thunar/Nautilus/Nemo/Caja/PCManFM-Qt** | ✅ gvfs | ✅ | ✅ | ✅ | ✅ | ⚠️ gvfs (Google Drive и др.) |
| **Krusader** | ✅ | ✅ KIO | ✅ | ⚠️ | ⚠️ | ❌ |
| **TC** | ✅ | ✅ плагин | ✅ | ✅ WFX | ✅ WFX | ✅ WFX (Google Drive, OneDrive, Dropbox, Box) |
| **DC** | ✅ | ✅ | ✅ | ✅ плагин | ⚠️ | ⚠️ |
| **Far** | ✅ плагин | ✅ плагин | ✅ плагин | ✅ плагин | ⚠️ | ❌ |
| **DOpus** | ✅ | ⚠️ | ✅ | ✅ | ✅ | ⚠️ |
| **Finder** | ⚠️ ftp:// | ❌ | ✅ | ✅ | ❌ | ✅ iCloud |
| **Explorer** | ❌ | ❌ | ✅ | ✅ | ✅ | ✅ OneDrive |
| **fman** | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |

**Вывод:** сеть — не «ещё один пункт меню», а источник ФС. Нужен единый слой VFS (локально/архив/remote/поиск/корзина), ленивые листинги, таймауты, переподключение, кеш метаданных, «открыть в терминале» не работает для remote — предусмотреть.

### 2.18. Плагины и расширения

- **Dolphin:** KIO-слейвы (протоколы), service menus (контекстные действия), плагины (Git, Nextcloud sync), вкладка «Сервисы» [S3].
- **Nautilus:** расширения (nautilus-python, C), скрипты `~/.local/share/nautilus/scripts`, `nautilus-compare`, `nautilus-preview`.
- **Nemo:** actions (`*.nemo_action`), плагины (nemo-compare, nemo-preview, nemo-media-columns, nemo-share), скрипты.
- **Caja:** расширения (caja-actions, caja-send-to, caja-open-terminal, caja-dropbox), скрипты `~/.config/caja/scripts` [S28].
- **Thunar:** UCA (custom actions) + thunarx-плагины (python); `thunar-archive-plugin`, `thunar-media-tags-plugin`.
- **PCManFM-Qt:** ограниченно; ставка на LXQt-интеграцию и внешние утилиты.
- **TC:** 4 типа плагинов — WCX (упаковщики), WDX (метаданные/колонки), WFX (ФС), WLX (viewer); крупнейшая экосистема [S10].
- **DC:** WCX/WDX/WFX/WLX + свой DSX (поиск); совместимость с TC-плагинами на Windows [S6].
- **Far:** плагины (панели, редактор, viewer, VFS), Lua-макросы, запись клавиатурных макросов, user menu [S11][S12].
- **fman:** Python-плагины, командная палитра Ctrl+P [S13].
- **DOpus:** viewer-плагины, скриптовый движок (JScript/VBScript), настраиваемые тулбары/шорткаты.
- **Explorer:** shell extensions (контекстное меню, preview handlers, property handlers).
- **Finder:** Quick Actions, Services, Extensions (Finder Sync), Shortcuts.

**Вывод:** расширяемость — это долгосрочная ставка. Для своего менеджера: (1) декларативные «действия» (как UCA/nemo_action) — дёшево и полезно; (2) плагины с API — дорого; (3) обязательно sandbox/лимиты для плагинов и явный список того, что они могут.

### 2.19. Терминал, редактор, сравнение папок

- **Терминал «открыть здесь»:** Dolphin F4 (встроенная панель, следует за папкой), Nemo F4, Krusader F9, fman F9, PCManFM-Qt Tools → Open Terminal, Thunar UCA, Caja расширение, Nautilus — расширение/«Open in Console», Explorer — «Открыть в терминале», Finder — Services «New Terminal at Folder».
- **Редактор:** TC F4, DC F4 (с подсветкой), Far F4, Krusader F4 (kparts), DOpus — внешний редактор; Dolphin/Nautilus/Nemo — «Open With»; Thunar — UCA; fman F4.
- **Сравнение папок:** Krusader Synchronizer, TC Sync dirs, DC Synchronize dirs, DOpus Synchronize; у остальных — нет (Nemo — только файлы через Meld).

**Вывод:** встроенный терминал (с follow-cwd) — must-have для Linux; «открыть в редакторе» — через ассоциации + явный выбор; сравнение папок — P1/P2, но sync-диалог (Krusader) — хороший референс.

---

## 3. Клавиатура и горячие клавиши

### 3.1. Ортодоксальная семья (TC / DC / Far / Krusader / fman)

| Клавиша | TC | DC | Far | Krusader | fman |
|---|---|---|---|---|---|
| F2 | Rename | Rename | User menu | Rename | — |
| F3 | View (Lister) | View | View | View | — |
| F4 | Edit | Edit | Edit | Edit | Edit |
| F5 | Copy | Copy | Copy | Copy | Copy |
| F6 | Move | Move | Move/Rename | Move | Move |
| F7 | New folder | New folder | New folder | New folder | New folder |
| F8 | Delete | Delete | Delete | Delete | Delete |
| F9 | Menu | Menu | Menu | Terminal | Terminal |
| F10 | Quit | Quit | Quit | Menu | — |
| Доп. | Alt+F7 поиск, Ctrl+Q quick view, Ctrl+M multi-rename, Space — размер папки | Alt+F7 поиск, Ctrl+Q quick view | F11 plugins, F12 screens, Alt+F6 link, Ctrl+PgDn — вход в архив, Ctrl+Q quick view | Ctrl+Y sync, Ctrl+F поиск | Ctrl+P переход, Shift+F6 rename, F11 copy path, Space select |

Источники: [S8][S9][S6][S11][S12][S4][S13].

### 3.2. GTK/десктопная семья (Nautilus / Nemo / Caja / Thunar / PCManFM-Qt)

| Клавиша | Nautilus | Nemo | Thunar | PCManFM-Qt |
|---|---|---|---|---|
| F2 | Rename | Rename | Rename | Rename |
| F3 | — | Split | — | Search |
| F4 | — | Terminal | — | — |
| F6 | — | — | — | Split |
| Ctrl+L | Location | Location | Location | Location |
| Ctrl+F | Search | Search | Search | Search |
| Ctrl+T | New tab | New tab | New tab | New tab |
| Ctrl+H | Hidden | Hidden | Hidden | Hidden |
| Ctrl+Z | Undo (1 level) | Undo | Undo (4.18+) | — |
| Space | Preview (Sushi) | Preview (plugin) | — | — |
| Del / Shift+Del | Trash / Delete | Trash / Delete | Trash / Delete | Trash / Delete |
| Ctrl+Shift+N | New folder | New folder | New folder | New folder |

### 3.3. KDE (Dolphin)

F2 — rename (batch при мультивыделении), F3 — split, F4 — terminal panel, Ctrl+F — search, Ctrl+L — location, Ctrl+Z/Ctrl+Shift+Z — undo/redo, Space — selection mode, Del/Shift+Del — trash/delete, Ctrl+D — duplicate, Shift+F5/F6 — copy/move to other view, Ctrl+F3 — focus other view, Ctrl+Shift+F3 — split to tabs, Shift+F3 — pop out, Ctrl+S — stash, Ctrl+Shift+T — reopen tab [S1][S2].

### 3.4. macOS Finder / Windows Explorer

| Клавиша | Finder | Explorer |
|---|---|---|
| F2 / Enter | Enter — rename | F2 — rename |
| Space | Quick Look | — (Space — выбрать) |
| Ctrl/Cmd+L | — (Option+Cmd+P path bar) | Ctrl+L — address |
| Ctrl/Cmd+F | Cmd+F — search | F3 / Ctrl+F — search |
| Tab | Cmd+T — new tab | Ctrl+T — new tab |
| Undo | Cmd+Z | Ctrl+Z |
| Trash | Cmd+Delete | Delete |
| Delete permanent | Option+Cmd+Delete | Shift+Delete |
| Views | Cmd+1/2/3/4 | Ctrl+Shift+1..8? |
| Preview | Space | Alt+P |
| Details | Cmd+I | Alt+Shift+P |
| Tags | Ctrl+1..7 | — |
| New folder | Cmd+Shift+N | Ctrl+Shift+N |

### 3.5. Коллизии, которые нужно решить заранее

| Клавиша | Командиры | Десктоп | Конфликт |
|---|---|---|---|
| F3 | View | Search (PCManFM-Qt) / Split (Dolphin) | **прямой конфликт** |
| F4 | Edit | Terminal (Dolphin/Nemo) | **прямой конфликт** |
| F5 | Copy | Refresh (Explorer/Nautilus) | **прямой конфликт** |
| F6 | Move | Split (PCManFM-Qt) | конфликт |
| F9 | Menu (TC/Far) | Terminal (Krusader/fman) / Sidebar (PCManFM-Qt) | конфликт |
| Space | размер папки / quick view (TC/Far) | Preview (Finder/Nautilus) / selection mode (Dolphin) | **три смысла** |
| Ctrl+Q | Quick View (TC/Far) | Quit (GTK-приложения) | конфликт |
| Ctrl+Z | — (нет undo) | Undo | конфликт ожиданий |

**Вывод для дизайна:** нельзя «смешать» две конвенции. Нужно выбрать одну (для Linux-десктопа логичнее GTK/KDE-конвенция: F2 rename, F3 search, F4 terminal, Ctrl+L путь, Space preview, Ctrl+Z undo) и дать полный ремаппинг + переключатель «как в Total Commander» (F3 view, F4 edit, F5 copy, F6 move, F7 mkdir, F8 delete). Подсказки на кнопках и в статусбаре должны показывать актуальные бинды; F-клавиши — на нижней панели, как в Far/TC.

---

## 4. UX-принципы, которые делают менеджер приятным

1. **Скорость запуска и отклика.** Открытие окна — мгновенно, список — из кеша, размеры/миниатюры/хеши — лениво и в фоне. TC Lister «грузит только то, что видно» — эталон для больших файлов [S8]. Никаких синхронных `stat` по 100k файлов в UI-потоке.
2. **Ничего не блокирует UI.** Копирование, поиск, индексация, расчёт размеров — отдельные job'ы; окно можно закрыть, операция продолжится (Nautilus), прогресс — в уведомлении/статусбаре [S24].
3. **Честный прогресс.** Скорость, ETA, график, «сколько осталось», пауза/возобновление, отмена; при 99% не «зависать» — показывать, что идёт финализация/синхронизация на диск. Windows и Plasma 6.4 — референсы [S42][S48].
4. **Отмена важнее подтверждений.** Undo последней операции (Ctrl+Z) вместо «Вы уверены?» на каждое действие; но undo — безопасный: проверять, что объект не изменён извне, не удалять чужие файлы (кейс Thunar #1027) [S22][S25].
5. **Предсказуемые конфликты.** Показывать, чем файлы отличаются (дата → размер → hash), а не только имена; «применить ко всем» с явной областью действия; авто-переименование и keep both; не выбирать «Overwrite» по умолчанию [S39][S40].
6. **Честные ошибки.** Текст: что не получилось, с каким путём, почему (EACCES/ENOSPC/EROFS), что можно сделать (повторить/пропустить/пропустить все/показать в папке). Не терять частичные файлы: `.part` + атомарный rename; лог операций.
7. **Клавиатура — первый класс.** Любое действие доступно с клавиатуры, бинды видны, ремаппинг, конфликтные F-клавиши решены явно. Type-to-search в списке (набор = фильтр), Enter — открыть, Esc — снять.
8. **Память о состоянии.** Вид/сортировка/колонки/размер миниатюр — per-folder (Dolphin, PCManFM-Qt); восстановление вкладок/сессии (Dolphin startup, Explorer restore); «назад/вперёд» с сохранением прокрутки и выделения; Ctrl+Shift+T — вернуть закрытую вкладку.
9. **Плотность и читаемость.** Настраиваемые колонки (TC WDX, DOpus, DC), естественная сортировка (file2 < file10), человекочитаемые размеры + байты, скрытие системных файлов, «показать скрытые» по Ctrl+H, тёмная тема по умолчанию следует системе.
10. **Доверие к данным.** Атомарная запись, проверка контрольных сумм после копирования (Thunar 4.18), лимиты корзины и автоочистка (Dolphin), запрет «undo rmdir» для непустых папок, явное различие trash/permanent delete в логах и уведомлениях.
11. **Единый центр операций.** Одна кнопка/панель, где видны все job'ы (копирование, распаковка, поиск, синхронизация), с паузой/отменой каждого; при закрытии окна — «операции продолжаются» с уведомлением.
12. **Доступность и предсказуемость.** Контраст, масштаб, screen reader, работа без мыши, никаких «магических» переименований без preview, подтверждение только для необратимого (permanent delete, перезапись без корзины).
13. **Расширяемость без страха.** Действия (UCA/nemo_action) — простые, плагины — с явными правами; пользователь должен видеть, что запустится, и уметь отключить.
14. **Антипаттерны:** блокирующий UI на больших папках; undo без инвалидации; «apply to all» на разнородные конфликты; скрытые ошибки копирования; потеря `.part`; разные F-клавиши в разных режимах; «поиск» без выбора области (текущая папка vs весь диск); размер папки, который считается при каждом выделении.

---

## 5. «Навороты последнего слова техники»

| Наворот | Кто делает | Что именно | Чем полезно / риски |
|---|---|---|---|
| **Мгновенный индексный поиск** | Spotlight, Everything, fsearch, Baloo, Tracker, Recoll | поиск по имени за миллисекунды по миллионам файлов; инкрементальная индексация (FSEvents/inotify); fuzzy/typo-tolerance | must-have для «ощущения современности»; риск: индекс жрёт диск/CPU, нужен явный контроль папок |
| **Семантический/AI-поиск** | Windows 11 (Copilot+ semantic search, AI Actions), macOS Spotlight (естественный язык), Linux-плагины | поиск по смыслу, «summarize», «ask Copilot», редактирование изображений (blur/erase/remove background) | полезно, но требует модели/облака; приватность; галлюцинации; обязательно fallback на обычный поиск [S37] |
| **Превью в реальном времени** | Finder Quick Look, Nautilus Sushi, Dolphin info panel, Windows preview pane, DOpus viewer | Space/панель: PDF, видео, офис, 3D, шрифты; в Finder — разметка/подпись/обрезка прямо в превью | снижает «открыл-закрыл»; нужен async + кеш + отмена |
| **Вкладки и сплит как стандарт** | Explorer (22H2+), Finder (tabs), Dolphin/Nemo/PCManFM-Qt/DOpus (split) | несколько папок в одном окне; два независимых вида | экономит окна; сплит — must для копирования |
| **Восстановление сессии** | Dolphin startup, Explorer restore windows, PCManFM-Qt reopen tabs | вкладки/окна/сплит после перезапуска | «продолжить с того же места»; осторожно с недоступными дисками |
| **Облака и sync-статус** | Explorer (OneDrive), Finder (iCloud), Dolphin (Nextcloud plugin), KIO rclone | статус синхронизации прямо в списке; «только в облаке» vs «локально» | ожидаемо в 2026; риск: зависимость от вендора |
| **График скорости и ETA** | Windows, Plasma 6.4 (KIO), TC | скорость, остаток, график, пауза | доверие к операции; не «чёрный ящик» [S42] |
| **Контрольные суммы после копирования** | Thunar 4.18, TC, Krusader, Dolphin (вкладка Checksums) | verify после записи; вставка ожидаемой суммы | защита от «тихих» ошибок; стоит времени |
| **Кастомные колонки и метаданные** | TC WDX, DOpus, DC | EXIF, длительность, битрейт, размер папки, хеш, теги | power-user сортировка/фильтры; сложность UI |
| **Теги, рейтинги, цвета** | Finder, Dolphin/Baloo, DOpus | цветные метки, звёзды, комментарии, Smart Folders | навигация без папок; нужен индекс и xattr |
| **Command palette / Go-To** | fman Ctrl+P, Spotlight, Krunner | нечёткий переход по часто используемым папкам/файлам | скорость; но не заменяет поиск по содержимому |
| **Табло дисков** | Krusader Disk Usage, DOpus folder sizes, Explorer storage, Baobab | топ-папки, занятое место, круговые диаграммы | «куда делось место»; лучше как отдельный инструмент |
| **Тёмные темы и анимации** | все | системная тема, плавные переходы, Mica/Breeze/Adwaita | ожидаемо; анимации отключаемы, иначе раздражают |
| **MTP/телефоны** | GVfs, Explorer, WFX | телефон как папка | нужен для камер/Android; часто медленно |
| **Пакетная обработка изображений** | DOpus, Caja extensions | конвертация/ресайз | приятный бонус; не ядро |

**Практический вывод:** «последнее слово» — это не AI ради AI, а **скорость + прозрачность + память состояния**. Индексный поиск, асинхронные превью, честный прогресс, undo и восстановление сессии дают больше «вау», чем семантический поиск, который пока есть только у Windows/macOS и требует облака/модели.

---

## 6. Что взять в свой менеджер (приоритеты)

**P0 (без этого не «менеджер»):**
- мгновенный список (кеш + async stat), type-to-search фильтр, Ctrl+F поиск по имени с выбором области;
- вкладки + опциональный сплит (F3/F6 — решить и задокументировать);
- сайдбар: места/диски/сеть/корзина; съёмные носители с eject; закладки;
- крошки + Ctrl+L (редактируемая строка, `~`, абсолютные пути);
- F2 rename (batch при мультивыделении), Ctrl+C/X/V, Del/Shift+Del, DnD между пейнами/окнами;
- конфликт: replace/skip/rename + apply-to-all + дата/размер; авто-имя;
- прогресс: пауза/отмена, скорость, ETA; операции в фоне; центр операций;
- корзина + undo последней операции (безопасный);
- превью: миниатюры async + Space-панель (изображения/текст/PDF — хотя бы через внешний рендерер);
- тёмная тема, настраиваемые колонки, сортировка natural.

**P1 (сильно повышает паритет):**
- массовое переименование: шаблон + счётчик + find/replace + preview + undo;
- очередь операций (несколько job'ов, пауза каждого, скорость/ETA, resume);
- хеши (SHA-256) и проверка после копирования; `.part` + атомарная запись;
- FTP/SFTP/SMB/WebDAV через VFS-слой; MTP — по возможности;
- архивы: extract/compress + вход в zip/tar как в папку;
- сравнение файлов (diff) и папок; sync (хотя бы one-way);
- кастомные действия (декларативные), «открыть в терминале» (follow-cwd), «открыть в редакторе»;
- теги/рейтинги/цвета (xattr + индекс) — если есть ресурс;
- поиск по содержимому (индекс: Baloo/Tracker/свой — выбрать по стоимости).

**P2 (дифференциация):**
- семантический/AI-поиск и AI-действия (с fallback и явным согласием);
- дубликаты (hash+size), поиск в архивах, поиск на remote;
- KRename-подобный мастер, макросы, плагины;
- облака (Nextcloud/Google Drive/OneDrive), rclone;
- табло дисков, пакетная обработка изображений, кастомные темы/анимации;
- MTP-устройства, WebDAV-монтирование, SSH-туннели.

---

## Источники

Нумерация соответствует ссылкам `[S#]` в тексте.

**Dolphin / KDE**
1. [S1] The Dolphin Handbook — Quick Tips: https://docs.kde.org/stable_kf6/en/dolphin/dolphin/quick-tips.html
2. [S2] Dolphin Command Reference: https://docs.kde.org/stable_kf6/en/dolphin/dolphin/command-reference.html
3. [S3] Dolphin (Wikipedia): https://en.wikipedia.org/wiki/Dolphin_(file_manager)
4. [S39] KDE Discuss: конфликт-диалог, «apply to all»: https://discuss.kde.org/t/simplify-the-file-conflict-overwrite-dialog-redesign/5938
5. [S40] KDE Discuss: «apply to all» по типам конфликтов: https://discuss.kde.org/t/when-moving-or-copying-files-the-apply-to-all-button-should-apply-differently-to-each-file-conflict-type/46922
6. [S46] KDE Discuss: «File already exists» + apply to all: https://discuss.kde.org/t/question-about-dolphins-file-already-exists-dialog-apply-to-all/12429
7. [S41] KIO::FileUndoManager: https://api.kde.org/kio-fileundomanager.html
8. [S42] KDE bug 391199 (график скорости): https://bugs.kde.org/show_bug.cgi?id=391199
9. [S43] Dolphin Checksums (how-to): https://howtogeek.com/hidden-kde-dolphin-features-you-should-know
10. [S52] Dolphin Checksums (makeuseof): https://makeuseof.com/ways-check-file-integrity-linux

**Krusader**
11. [S4] Krusader Features: https://docs.kde.org/trunk_kf6/en/krusader/krusader/features.html
12. [S5] Krusader Synchronizer: https://docs.kde.org/trunk_kf6/en/krusader/krusader/synchronizer.html
13. [S44] TC: диалог Overwrite (используется также для сверки с Krusader): https://madsenworld.dk/tcmd/onlinehelp_dark/totalcmd.chm/dlg_overwrite.htm

**Total Commander / Double Commander / Far**
14. [S8] Total Commander features: https://totalcommander.pro/features.html
15. [S9] TC overwrite dialog: https://madsenworld.dk/tcmd/onlinehelp_dark/totalcmd.chm/dlg_overwrite.htm
16. [S10] TC plugins (WCX/WDX/WFX/WLX): https://softnexi.net/software/windows/total-commander
17. [S6] Double Commander «What is DC»: https://doublecmd.github.io/doc/en/about.html
18. [S7] Double Commander site: https://doublecommander.com/
19. [S11] Far Manager (Wikipedia): https://en.wikipedia.org/wiki/Far_Manager
20. [S12] Far Manager intro / hotkeys: https://conemu.github.io/en/FarManager.html

**GTK-менеджеры**
21. [S18] Thunar Bulk Renamer: https://docs.xfce.org/xfce/thunar/bulk-renamer/start
22. [S19] Thunar Custom Actions: https://docs.xfce.org/xfce/thunar/custom-actions
23. [S20] Thunar: работа с файлами (undo, свойства): https://docs.xfce.org/xfce/thunar/working-with-files-and-folders
24. [S21] Xfce 4.18 tour (undo/redo, checksums): https://xfce.org/about/tour418
25. [S22] Thunar issue #1027 (опасный undo): https://gitlab.xfce.org/xfce/thunar/-/issues/1027
26. [S50] Thunar NEWS (вкладка Permissions): https://gitlab.xfce.org/xfce/thunar/-/raw/master/NEWS
27. [S23] Nautilus: переименование нескольких файлов: https://help.gnome.org/gnome-help/files-rename-multiple.html
28. [S24] GNOME Discourse: прогресс-диалог/пауза: https://discourse.gnome.org/t/add-a-progress-dialogue-to-nautilus/33808
29. [S25] Nautilus undo (bug 167501): https://bugzilla.gnome.org/show_bug.cgi?id=167501
30. [S47] Nautilus: практический гид по поиску/навигации: https://rottenwifi.com/using-file-manager-nautilus-in-ubuntu-linux
31. [S26] Nemo (LinuxLinks): https://www.linuxlinks.com/nemo-file-manager-cinnamon-desktop-environment/
32. [S27] Nemo: F3/F4 и плагины: https://www.siberoloji.com/how-to-use-nemo-file-manager-effectively-with-cinnamon-desktop-on-linux-mint
33. [S51] Nemo undo manager (source): https://github.com/linuxmint/nemo/blob/master/src/nemo-view.c
34. [S28] Caja (MATE docs): https://mate-desktop.org/docs/user/applications/caja/
35. [S29] Caja (LinuxLinks): https://www.linuxlinks.com/caja-file-manager-mate-desktop/
36. [S30] PCManFM-Qt (LXQt wiki): https://lxqt-project.org/wiki/Pcmanfm-qt.html
37. [S31] PCManFM-Qt (Lubuntu manual): https://manual.lubuntu.me/master/2/2.4/2.4.4/pcmanfm-qt.html
38. [S32] PCManFM-Qt CHANGELOG: https://github.com/lxqt/pcmanfm-qt/blob/master/CHANGELOG

**fman / Directory Opus**
39. [S13] fman shortcuts: https://fman.io/docs/shortcuts
40. [S14] fman basics: https://fman.io/docs
41. [S15] Directory Opus features: https://dopus.com/download
42. [S16] Directory Opus: The Lister: https://docs.dopus.com/doku.php?id=basic_concepts:the_lister
43. [S17] Directory Opus 12 Reference Manual (PDF): https://directory-opus.de/assets/files/Opus12_Reference_Manual.pdf

**Finder / Windows Explorer**
44. [S33] Finder: organize files: https://support.apple.com/guide/mac-help/organize-your-files-in-the-finder-mchle9f0a1b2/mac
45. [S34] Finder: change view: https://support.apple.com/guide/mac-help/change-folders-displayed-finder-mac-mchldaafb302/mac
46. [S35] Finder: tags: https://support.apple.com/guide/mac-help/tag-files-and-folders-mchlp15236/mac
47. [S36] Windows 11 File Explorer features: https://forgepc.co.uk/picks/best-windows-11-file-explorer-features-2026
48. [S53] Windows 11 24H2/25H2: обзор улучшений: https://windowscentral.com/microsoft/windows-11/file-explorers-best-features-available-in-2025-on-windows-11-version-25h2-and-24h2
49. [S37] Windows 11 AI actions: https://blogs.windows.com/windowsexperience/2025/10/16/new-experiences-currently-rolling-out-for-windows-11
50. [S38] Windows conflict / merge folders: https://windowsforum.com/tutorials/how-to-safely-merge-folders-in-windows-10-and-11-file-explorer-conflict-choices-and-robocopy.449854
51. [S48] Windows copy dialog: https://howto.mediadoma.com/speed-up-file-copying-in-windows-11-hotkeys-robocopy-teracopy-and-a-zip-archive

**Индексация и поиск**
52. [S45] Baloo (KDE UserBase): https://userbase.kde.org/Baloo
53. [S49] Vicinae: file search backends (Spotlight/Everything): https://docs.vicinae.com/file-search
54. fsearch (macOS-порт, для сравнения подходов): https://github.com/noahdunnagan/fsearch
55. Dolphin Handbook (PDF): https://docs.kde.org/trunk_kf6/en/dolphin/dolphin/dolphin.pdf
