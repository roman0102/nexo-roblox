# Kirino Go — TypeScript / TapTap Maker Export (`nexo`)

- **Entities**: 36 | **Mechanics**: 4 | **Story Nodes**: 4 | **Elements**: 4

## Usage (TapTap Maker / Cocos / Vite / Phaser / Three.js)
```ts
import { getEntity, getElementMultiplier, KIRINO_ENTITY_IDS } from './kirino.db';

const unit = getEntity(KIRINO_ENTITY_IDS.ARIA_GUIDE);
const mult = getElementMultiplier('radiant', 'necrotic');
```

Drop `KIRINO_TAPTAP_SKILL.md` into your TapTap 制造 Skills or `.cursor/rules/` / `CLAUDE.md` so AI coding agents never hallucinate IDs or bypass E01–E05 verification.
