import SwiftUI
import UIKit

struct ContentView: View {
    @State private var testText = ""
    @FocusState private var testFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("試打") {
                    TextField("在這裡用豬排注音輸入法試打（可接外接鍵盤）", text: $testText, axis: .vertical)
                        .focused($testFocused)
                        .submitLabel(.done)
                    Text("記得先在鍵盤列長按地球鍵（或點地球圖示）選「豬排注音輸入法」，再開始輸入。外接鍵盤請至「設定 > 一般 > 鍵盤 > 硬體鍵盤」選 ABC（美式）。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("啟用步驟") {
                    steps
                }

                Section("外接鍵盤操作") {
                    LabeledContent("空白鍵 Space", value: "選第一個字 / 上屏一詞")
                    LabeledContent("Enter", value: "整句上屏")
                    LabeledContent("↓ / Tab", value: "開啟候選窗（每頁 9 個）")
                    LabeledContent("數字 1–9", value: "候選窗開啟時選字（平時是注音鍵）")
                    LabeledContent("← / →", value: "換頁；回頭重選前一個詞段")
                    LabeledContent("↑ / ↓", value: "候選窗內移動")
                    LabeledContent("Esc", value: "關候選窗 / 取消組字")
                    LabeledContent("Backspace", value: "刪注音→刪音節→回復上一詞段")
                    LabeledContent("Shift（單按、放開時切換）", value: "中文 / 英文切換（Shift+其他鍵不切換）")
                    LabeledContent("` + 鍵", value: "全形標點符號（`+, = ，）")
                }

                Section("大千鍵位（微軟新注音預設）") {
                    Text("聲母：1ㄅ qㄆ aㄇ zㄈ 2ㄉ wㄊ sㄋ xㄌ eㄍ dㄎ cㄏ rㄐ fㄑ vㄒ 5ㄓ tㄔ gㄕ bㄖ yㄗ hㄘ nㄙ")
                    Text("介母：uㄧ jㄨ mㄩ")
                    Text("韻母：8ㄚ iㄛ kㄜ ,ㄝ 9ㄞ oㄟ lㄠ .ㄡ 0ㄢ pㄣ ;ㄤ /ㄥ -ㄦ")
                    Text("聲調：空白鍵=1聲、6=2聲ˊ、3=3聲ˇ、4=4聲ˋ、7=輕聲˙")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("詞庫與詞頻") {
                    Text("內建詞庫由小麥輸入法（McBopomofo，MIT 授權）的 BPMFBase／BPMFMappings 與 phrase.occ 詞頻轉換而成（174,894 筆），依詞頻排序；你選過的字詞會自動提高之後的排序（動態學習），可在鍵盤候選列按「重設學習」清除。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("本版本不需要開啟「完全存取」：不連網、不讀取你打過的內容傳送到任何地方，學習詞頻只存在輸入法擴充自己的儲存空間。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("開啟系統設定") {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("前往「設定」加入鍵盤", systemImage: "gearshape")
                    }
                }
            }
            .navigationTitle("豬排注音輸入法")
            .onAppear { testFocused = true }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 8) {
            step(1, "到「設定 > 一般 > 鍵盤 > 鍵盤 > 加入新鍵盤…」")
            step(2, "選擇「豬排注音輸入法」（ChuYinTyping）。不需要開啟「允許完全存取」。")
            step(3, "在任何文字欄位長按地球鍵選「豬排注音輸入法」，或接上藍牙/USB 外接鍵盤後直接打字（請把硬體鍵盤layout 設為 ABC 美式）。")
            step(4, "打注音＋聲調，按空白鍵選字、Enter 上屏整句；按 ↓ 開候選窗用數字鍵選字。")
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor, in: Circle())
            Text(text)
                .font(.callout)
        }
    }
}
