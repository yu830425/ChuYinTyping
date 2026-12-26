# Third-party data notice

`Resources/dictionary.tsv` is derived from the McBopomofo project
(https://github.com/openvanilla/McBopomofo):

- `Source/Data/BPMFBase.txt` — single-character Bopomofo readings
- `Source/Data/BPMFMappings.txt` — phrase Bopomofo readings
- `Source/Data/phrase.occ` — word occurrence counts (word frequency)

McBopomofo is distributed under the MIT License; the full license text is
in `McBopomofo-MIT.txt` in this directory. The conversion is performed by
`Tools/build_dictionary.py`: entries whose word consists solely of
Bopomofo symbols, ASCII words, or readings outside the Bopomofo alphabet
are dropped; remaining entries are emitted as
`word<TAB>reading<TAB>frequency`, grouped by reading and sorted by
descending frequency.

All other source code in this project is original work for ChuYinTyping.
