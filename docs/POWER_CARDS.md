# Power Chess card reference

All 24 cards from the supplied reference sheet, in sheet order (6 columns x 4 rows).
Card artwork lives in `PocketChess/Resources/Assets.xcassets/Cards/card_<id>.imageset`
and `WebAssets/cards/card_<id>.png`.

## General rules

- Each player brings 6 cards. **Quick Play** deals one random card from each category;
  a **Custom Deck** holds exactly 6 different cards chosen by the player. The opponent of a
  custom deck receives Quick Play cards.
- A Power Card can be played once per game, only on your own turn, and only when no other
  card is waiting for input. Every card takes effect instead of a normal move and ends your turn
  unless it grants extra actions (for example Rook's Sprint or Double Jump).
- While a card is waiting for a target, the prompt bar below the board shows the valid
  squares, choices, **Finish** (when a partial effect may be kept) and **Cancel**. Cancelling
  restores the position before the card was played and does not consume the card.
- Walls, protected pieces and shields last until the opponent completes their next turn.
- Kings can never be captured. Checkmate and stalemate are evaluated after every completed
  card or move. Protected pieces cannot be captured by any normal move or card effect.
- A blocked or impossible card cannot be started: the app explains why instead of wasting it.

## Card list

| # | Card | Category | Text on the card |
| --- | --- | --- | --- |
| 1 | Royal Shield | King | Your king cannot be captured this turn. |
| 2 | Royal Retreat | King | Move your king to any empty square. |
| 3 | Emergency Call | King | Bring a captured piece back to the board. |
| 4 | Last Stand | King | If your king is in check, block it with any piece. |
| 5 | Rook's Sprint | Rook | Move the rook again this turn. |
| 6 | Castle Wall | Rook | Place a temporary wall on any empty squares in a straight line. |
| 7 | Rook Cannon | Rook | Capture a piece anywhere on the same rank or file. |
| 8 | Rook Teleport | Rook | Move the rook to any empty square. |
| 9 | Sniper | Queen | Fly over and capture any piece on the board. |
| 10 | Queen's Gambit | Queen | Move the queen like a knight (b L-shape). |
| 11 | Royal Dominance | Queen | Capture up to 2 pieces with one move. |
| 12 | Chaos Move | Queen | Move the queen to any square, ignoring pieces. |
| 13 | Long Shot | Bishop | Capture a piece on the longest diagonal. |
| 14 | Bishop Portal | Bishop | Teleport to any square of your color. |
| 15 | Diagonal Barrage | Bishop | Capture up to 2 pieces on different diagonals. |
| 16 | Color Control | Bishop | All your pieces on this color are safe this turn. |
| 17 | Knight Jump | Knight | Move to any square within 3 spaces. |
| 18 | Double Jump | Knight | Move the knight twice. |
| 19 | Fork | Knight | Capture 2 pieces with one move. |
| 20 | Knight Swap | Knight | Swap places with any piece. |
| 21 | En Passant | Pawn | Capture a pawn that just moved two squares. |
| 22 | Promotion Boost | Pawn | Promote to any piece (queen, rook, bishop or knight). |
| 23 | Pawn Rush | Pawn | Move two squares forward. |
| 24 | Sacrifice | Pawn | Offer this pawn to remove an enemy piece. |

## King cards

### Royal Shield

- **ID:** `king_royal_shield`
- **Artwork:** `card_king_royal_shield.png`
- **Card text (original):** Your king cannot be captured this turn.
- **Implemented rule:** For the opponent's next turn, special capture effects cannot target your king. Normal check, checkmate and king-safety rules still apply. The king is never capturable.

### Royal Retreat

- **ID:** `king_royal_retreat`
- **Artwork:** `card_king_royal_retreat.png`
- **Card text (original):** Move your king to any empty square.
- **Implemented rule:** Teleport your king to any empty square where it is not in check. It may not land on a piece, cross a wall, or castling-rights-related squares do not apply. This is not castling.

### Emergency Call

- **ID:** `king_emergency_call`
- **Artwork:** `card_king_emergency_call.png`
- **Card text (original):** Bring a captured piece back to the board.
- **Implemented rule:** Choose one of your captured non-king pieces and place it on an empty square on your own half of the board. The position must leave your king safe.

### Last Stand

- **ID:** `king_last_stand`
- **Artwork:** `card_king_last_stand.png`
- **Card text (original):** If your king is in check, block it with any piece.
- **Implemented rule:** When a rook, bishop or queen checks your king, relocate one friendly non-king piece to an empty square between the attacker and the king. The final position must leave your king safe.

## Rook cards

### Rook's Sprint

- **ID:** `rook_rooks_sprint`
- **Artwork:** `card_rook_rooks_sprint.png`
- **Card text (original):** Move the rook again this turn.
- **Implemented rule:** Choose a rook and make two legal rook moves with it this turn. Each move must obey rook movement, walls, protected pieces and king safety.

### Castle Wall

- **ID:** `rook_castle_wall`
- **Artwork:** `card_rook_castle_wall.png`
- **Card text (original):** Place a temporary wall on any empty squares in a straight line.
- **Implemented rule:** Place a stone wall on one to three consecutive empty squares in a straight line. Walls block movement, lines and attacks, cannot be occupied, and vanish after the opponent completes their next turn.

### Rook Cannon

- **ID:** `rook_cannon`
- **Artwork:** `card_rook_cannon.png`
- **Card text (original):** Capture a piece anywhere on the same rank or file.
- **Implemented rule:** Pick a rook, then capture an enemy non-king piece on its rank or file. It ignores intervening pieces, but not walls, protection or king safety.

### Rook Teleport

- **ID:** `rook_teleport`
- **Artwork:** `card_rook_teleport.png`
- **Card text (original):** Move the rook to any empty square.
- **Implemented rule:** Teleport one of your rooks to any empty, wall-free square that leaves your king safe.

## Queen cards

### Sniper

- **ID:** `queen_sniper`
- **Artwork:** `card_queen_sniper.png`
- **Card text (original):** Fly over and capture any piece on the board.
- **Implemented rule:** With a queen on the board, remove any enemy non-king piece anywhere, regardless of blockers or walls. Your king must be safe afterwards. The queen stays where she is.

### Queen's Gambit

- **ID:** `queen_queens_gambit`
- **Artwork:** `card_queen_queens_gambit.png`
- **Card text (original):** Move the queen like a knight (b L-shape).
- **Implemented rule:** Move one of your queens in a knight's L-shape, jumping over pieces. It may land on an empty square or capture an enemy non-king piece. Your king must stay safe.

### Royal Dominance

- **ID:** `queen_royal_dominance`
- **Artwork:** `card_queen_royal_dominance.png`
- **Card text (original):** Capture up to 2 pieces with one move.
- **Implemented rule:** Your queen advances along one queen line and captures up to two enemy non-king pieces on that ray. It stops on the last captured piece. It cannot pass a wall, a friendly piece, a protected piece, or a third enemy.

### Chaos Move

- **ID:** `queen_chaos_move`
- **Artwork:** `card_queen_chaos_move.png`
- **Card text (original):** Move the queen to any square, ignoring pieces.
- **Implemented rule:** Teleport a queen to any square, ignoring pieces. It cannot land on a friendly piece or wall. It may capture one enemy non-king piece. Your king must stay safe.

## Bishop cards

### Long Shot

- **ID:** `bishop_long_shot`
- **Artwork:** `card_bishop_long_shot.png`
- **Card text (original):** Capture a piece on the longest diagonal.
- **Implemented rule:** With a bishop on the board, capture any enemy non-king piece on either of the two longest diagonals (a1-h8 or a8-h1), regardless of blockers. The bishop stays in place.

### Bishop Portal

- **ID:** `bishop_portal`
- **Artwork:** `card_bishop_portal.png`
- **Card text (original):** Teleport to any square of your color.
- **Implemented rule:** Teleport one of your bishops to any empty, wall-free square of the same square colour as its current square, if your king stays safe.

### Diagonal Barrage

- **ID:** `bishop_diagonal_barrage`
- **Artwork:** `card_bishop_diagonal_barrage.png`
- **Card text (original):** Capture up to 2 pieces on different diagonals.
- **Implemented rule:** Capture up to two enemy non-king pieces, each the first piece on a different diagonal ray from one of your bishops. The bishop stays in place. Walls and pieces block rays.

### Color Control

- **ID:** `bishop_color_control`
- **Artwork:** `card_bishop_color_control.png`
- **Card text (original):** All your pieces on this color are safe this turn.
- **Implemented rule:** Choose one of your bishops. Every friendly piece standing on the same square colour as that bishop becomes immune to enemy captures until the opponent completes their next turn.

## Knight cards

### Knight Jump

- **ID:** `knight_knight_jump`
- **Artwork:** `card_knight_knight_jump.png`
- **Card text (original):** Move to any square within 3 spaces.
- **Implemented rule:** Teleport one of your knights to any square within three squares measured as a king's distance (Chebyshev distance 1 to 3). It may capture an enemy non-king piece. Your king must stay safe.

### Double Jump

- **ID:** `knight_double_jump`
- **Artwork:** `card_knight_double_jump.png`
- **Card text (original):** Move the knight twice.
- **Implemented rule:** Choose a knight and make two consecutive legal knight moves with the same knight. Captures are allowed on either move. Each move must leave your king safe.

### Fork

- **ID:** `knight_fork`
- **Artwork:** `card_knight_fork.png`
- **Card text (original):** Capture 2 pieces with one move.
- **Implemented rule:** Make a legal knight capture. Then also capture one other enemy non-king piece attacked by the knight from its new square. The final position must leave your king safe.

### Knight Swap

- **ID:** `knight_swap`
- **Artwork:** `card_knight_swap.png`
- **Card text (original):** Swap places with any piece.
- **Implemented rule:** Swap one of your knights with any non-king piece, friendly or enemy. Both kings must be safe after the atomic swap.

## Pawn cards

### En Passant

- **ID:** `pawn_en_passant`
- **Artwork:** `card_pawn_en_passant.png`
- **Card text (original):** Capture a pawn that just moved two squares.
- **Implemented rule:** Perform a legal en passant capture against an enemy pawn that just moved two squares. If no legal en passant capture exists, this card cannot be activated.

### Promotion Boost

- **ID:** `pawn_promotion_boost`
- **Artwork:** `card_pawn_promotion_boost.png`
- **Card text (original):** Promote to any piece (queen, rook, bishop or knight).
- **Implemented rule:** Promote one of your pawns in place, anywhere on the board, into a queen, rook, bishop or knight. The new piece keeps the pawn's piece identity.

### Pawn Rush

- **ID:** `pawn_pawn_rush`
- **Artwork:** `card_pawn_pawn_rush.png`
- **Card text (original):** Move two squares forward.
- **Implemented rule:** Advance one of your pawns two squares forward, even if it has moved before. Both squares must be empty and wall-free. It cannot enter the last rank. If it starts from its home rank, the opponent may capture it en passant.

### Sacrifice

- **ID:** `pawn_sacrifice`
- **Artwork:** `card_pawn_sacrifice.png`
- **Card text (original):** Offer this pawn to remove an enemy piece.
- **Implemented rule:** Remove one of your pawns and one enemy non-king piece anywhere on the board. Your king must be safe afterwards. Both pieces count as captured.
