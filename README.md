# Xưởng Xe Chiến (tên tạm)

Lắp xe từ từng khối, rồi cho hai xe đấu nhau. Xe tự đánh, muốn thì giành quyền lái. Lõi nổ là thua.

Cần Godot 4.7. Mở project rồi nhấn F5.

## Phím

**Trong xưởng**

| Phím | Tác dụng |
|---|---|
| Chuột trái / phải | Đặt / xóa khối |
| Kéo chuột trái ở chỗ trống, hoặc giữ chuột phải kéo | Xoay góc nhìn mọi hướng, kể cả gầm xe |
| Phím mũi tên / lăn chuột | Xoay góc nhìn / zoom |
| Q | Đổi ngăn Khung xe / Vũ khí |
| 1–9, 0 | Chọn món trong ngăn đang mở, Esc để bỏ chọn |
| R / T | Xoay món 90° (Shift+R xoay ngược) / đổi mặt gắn |
| M | Bật tắt lắp đối xứng trái phải |
| Ctrl+Z / Ctrl+Y | Hoàn tác / làm lại |
| F / Enter | Lái thử / vào đấu |
| N | Tắt bật tiếng (chỉnh to nhỏ ở nút loa) |

**Trong trận**

| Phím | Tác dụng |
|---|---|
| Tab | Giành lái hoặc trả cho máy |
| WASD hoặc phím mũi tên | Lái |
| Space / B | Bắn / ném bom |
| R | Lật xe dậy |
| C | Đổi góc nhìn |
| N | Tắt bật tiếng |
| Esc | Về xưởng |

## Vũ khí

| Món | Cách đánh | Độ giật |
|---|---|---|
| Súng máy | Bắn nhanh, xả lâu thì nòng nảy lên và đạn tản ra | Đẩy xe lùi từ từ |
| Đại bác | Đạn bay cầu vồng, chạm là nổ lan, 2,5 giây một phát | Hất xe lùi mạnh, chồm đầu |
| Pháo laze | Tháp pháo cao hai ô, bắn qua đầu khối phía trước. Nạp 0,6 giây, quét tia 1,2 giây rồi nghỉ. Tia xuyên sang khối thứ hai | Nhẹ |
| Tên lửa | Loạt bốn quả tự lượn theo xe địch. Nấp sau vật cản hoặc chạy ngang nhanh thì né được | Nhẹ |
| Phun lửa | Tầm ngắn, quét rộng, khối trúng lửa còn cháy thêm 2,4 giây | Gần như không |
| Súng điện | Tự giật khi địch lại gần, hướng nào cũng tới. Nhảy qua bốn khối, làm xe địch chết máy 0,4 giây | Không |
| Bánh răng cưa | Chạm là nghiền, hất xe địch | Không |
| Găng đấm | Tự đấm khi địch ở ngay trước mặt, hất văng cả xe | Đẩy lùi vừa |
| Bom | Ném một lần khi địch ở gần. Bị bắn trúng khi còn trên xe thì nổ ngay trên xe mình | Không |
| Rải mìn | Vừa chạy vừa tự thả mìn ra sau, tối đa ba quả trên sân cho mỗi thùng | Không |

## Luật

- Điểm lắp ráp chọn ngay trong xưởng: Tự do (mặc định, không giới hạn), 100, 200 hoặc 500. Xe mẫu và đối thủ không quá 100 điểm, trừ Trùm Voi Thép 329 điểm.
- Màu thân và màu viền chọn trong xưởng, lưu cùng xe. Đối thủ trùng màu với bạn thì tự đổi sang màu khác.
- Khung lắp rộng 13 × 9 × 15 ô. Khối phải nối về lõi thì mới được đấu.
- Khối hết máu thì vỡ. Phần nào không còn nối về lõi thì rụng theo.
- Xe hết vũ khí và chỉ còn dưới 2 bánh thì lõi quá nhiệt, tụt máu dần.
- Từ giây 45 tường gai ép vào. Tới giây 90, xe nào còn nhiều phần trăm máu lõi hơn thì thắng.

## Chỉnh số

| Muốn đổi | Mở |
|---|---|
| Máu, nặng, giá, sát thương, độ giật (`recoil`) từng món | `data/parts/*.tres` bằng Inspector |
| Nòng thụt (`slide`), nòng nảy (`climb`), tốc độ xoay nòng | `_init()` trong `machine_gun.gd`, `cannon.gd`, `laser.gd`, `rocket_pod.gd` |
| Thời gian nạp, thời gian quét, độ xuyên của laze | hằng số đầu file `scripts/vehicle/weapons/laser.gd` |
| Độ nhún và độ bám của bánh | hằng số đầu file `scripts/vehicle/wheel.gd` |
| Tay lái, sát thương húc | hằng số đầu file `scripts/vehicle/vehicle.gd` |
| Lực cản, tốc độ tối đa | `scripts/vehicle/drivetrain.gd` |
| Thời gian trận, tường ép | hằng số đầu file `scripts/game/battle.gd` |
| Bảng màu sơn | `PAINTS`, `TRIMS` trong `scripts/ui/build_hud.gd` |
| Lửa phun, tia điện, pháo giấy, số sát thương | `scripts/game/fx_glow.gd` |
| To nhỏ của từng tiếng và của nhạc | `BOOK`, `MUSIC` trong `scripts/game/sfx.gd` |
| Thay hẳn một tiếng hoặc bài nhạc | chép đè file cùng tên trong `assets/audio/` |
| Đèn quét ở sân | `scripts/game/arena_show.gd` |
| Màu trời, độ rực của sân và xưởng | WorldEnvironment trong `scenes/arena.tscn`, `scenes/garage.tscn` |
| Các mức điểm cho chọn | `BUDGETS` trong `scripts/ui/build_hud.gd` |
| Kích thước khung lắp | `LOW`, `HIGH` trong `scripts/core/blueprint.gd` |

## Thêm món mới

1. Dựng mô hình trong `tools/blender/parts.blend`, mỗi món một collection. Một ô là 0,5 m, đầu món hướng về -Z khi vào Godot.
2. Xuất ra `assets/parts/`:

   ```
   flatpak run org.blender.Blender -b "$PWD/tools/blender/parts.blend" --python "$PWD/tools/blender/export_parts.py"
   ```

3. Chép một file trong `data/parts/`, đổi `id`, `model`, các ô chiếm, mặt gắn và hình va chạm. Món tự hiện trong bảng chọn theo `order`.
4. Chỉ khi món có hành vi mới thì mới cần thêm script trong `scripts/vehicle/weapons/` và một dòng trong `weapon.gd`.

`build_parts.py` là script đã dựng các món có sẵn. Chạy lại thì nó chỉ thêm món còn thiếu vào `parts.blend`. Thêm `-- --redo=laser` để dựng lại riêng một món. Đừng dùng `--force` nếu đã sửa tay, vì khi đó nó dựng lại tất cả từ đầu.

## Mã nguồn

- `scripts/core/`: bản vẽ xe và luật lắp ghép, không dính tới hình ảnh.
- `scripts/vehicle/`: xe, bánh, khối, vũ khí, người lái và máy lái.
- `scripts/game/`: xưởng, trận đấu, camera, hiệu ứng, âm thanh.
- `scripts/ui/`: giao diện.

## Nguồn tài nguyên

- Texture: chỉnh lại từ ảnh của [ambientCG](https://ambientcg.com), giấy phép CC0.
- Font: Paytone One và Nunito, giấy phép OFL (kèm trong `assets/ui/fonts/`).
- Nhạc: [Cyber Runner](https://opengameart.org/content/cyber-runner-music) của ansimuz (trận đấu) và [Space City](https://opengameart.org/content/space-city) của MintoDog (xưởng), giấy phép CC0.
- Tiếng động: trộn và chỉnh lại từ các bộ CC0 trên [OpenGameArt](https://opengameart.org) của Kenney (Sci-Fi Sounds, Interface Sounds, 63 Digital sound effects), rubberduck (25 bang/firework, 100 SFX, 100 metal and wood), Thimras (Cannon fire), faxcorp (Electricity pack), eXpl0it3r (Applause), StarNinjas (Crowd shouting).
- Tiếng động cơ, cưa, lửa, tia laze, còi báo và nhạc hiệu thắng thua: tổng hợp riêng cho game.
- Mô hình xe và biểu tượng: làm riêng cho game.
