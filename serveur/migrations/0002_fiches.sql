-- Fiche d'une map en attente de son fichier.
CREATE TABLE fiches (map TEXT NOT NULL, joueur TEXT NOT NULL, donnees TEXT NOT NULL, fin INTEGER NOT NULL, PRIMARY KEY (map, joueur));
