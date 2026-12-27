-- Totaux recalculés avec le bonus de maps jouées (voir `total` dans src/scores.js).
UPDATE joueurs SET points = COALESCE((SELECT SUM(q.p * pow(0.95, q.r)) FROM (SELECT s.points p, ROW_NUMBER() OVER (ORDER BY s.points DESC) - 1 r FROM scores s WHERE s.joueur = joueurs.id AND s.points > 0) q WHERE q.r < 1000), 0)
  + (1250.0 / 3) * (1 - pow(0.995, MIN(1000, (SELECT COUNT(*) FROM scores s WHERE s.joueur = joueurs.id AND s.points > 0))));
