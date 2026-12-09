# Home recommendation layout collapse

User runtime evidence: 17.06.0, home tab, AJXCollectioinView section 6, five individually selected AJXImageView images with matching template-prefix source hashes. Screenshot shows empty image space with the original card text and waterfall frame remaining. The prior image hide approach does not change collection layout.

Host Mach-O confirms AJXCollectionViewElement and AJXCollectionViewElement2 implement:
- collectionView:layout:sizeForItemAtIndexPath: – `{CGSize=dd}40@0:8@16@24@32`
- collectionView:layout:minimumInteritemSpacingForSectionAtIndex: – `d40@0:8@16@24q32`
- collectionView:layout:insetForSectionAtIndex: – `{UIEdgeInsets=dddd}40@0:8@16@24q32`

Model traversal uses confirmed listModel, sections or getSectionModel:, cells, rootCellModel, childrenArray, propertyModel, attributeProps. Reference package exposes identifiers cc-feed-waterfall-cell, cc-feed-tabs-cell, cc-feed-spacer-cell and atom-new-rank-info-by-type-v2; match exact class tokens only. No section index hardcoded and no raw user content or images stored. Runtime requires 17.06.0, main thread, home tab, AJXCollectioinView and AJXCollectionViewWaterfallLayout, and explicit enabled preference. Unknown models keep original dimensions. Only all-matching sections have vertical spacing and inset reduced. Native headers/footer not classified are deliberately preserved. Native data/index counts stay unchanged, and disabling preference invalidates layout to restore normal dimensions. Existing image rules stay intact. Actual visibility, any host minimum height constraints, and dynamic updates remain device-test items.
