---
title: ADR-001 Swift EventKit vs Alternatives
type: adr
status: Accepted
date: 2026-03-16
tags:
- project/calkit
---

# ADR-001: Swift + EventKit comme stack CLI

> Copié de l'ancien vault de notes le 30/12/2026.

## Status

Accepted

---

## Context

calkit a besoin d'un accès unifié aux calendriers et rappels de l'utilisateur sur macOS, en agrégeant tous les fournisseurs (Gmail, Office 365, iCloud, Fastmail, CalDAV) sans configuration d'authentification supplémentaire.

Plusieurs approches ont été évaluées pour répondre à ce besoin.

---

## Decision

Utiliser Swift avec le framework natif EventKit d'Apple, compilé avec Xcode Command Line Tools en binaire unique autonome.

---

## Consequences

### Positive

- Zéro configuration d'authentification : EventKit utilise les comptes déjà configurés dans Réglages Système > Comptes Internet
- API native Apple avec garantie de pérennité et rétrocompatibilité
- Accès lecture et écriture à tous les fournisseurs CalDAV/Exchange/iCloud
- Performances instantanées (store local, pas de réseau au runtime)
- Binaire autonome ~1 Mo, zéro dépendance runtime
- Déploiement multi-machine : copier le binaire

### Negative

- macOS uniquement (pas de Linux)
- Demande d'autorisation Calendrier au premier lancement (comportement macOS standard)
- Xcode Command Line Tools requis pour la compilation

---

## Alternatives Considered

### Option 1 : Serveurs MCP dédiés par fournisseur (gmail-mcp, ms-365-mcp, fastmail-mcp…)

Approche avec un connecteur MCP par fournisseur de calendrier.

**Rejected because** : un connecteur par fournisseur à maintenir, gestion de tokens OAuth séparés par fournisseur, projets immatures (2-80 étoiles GitHub, mainteneurs uniques), risque de dépendance à des projets abandonnés.

### Option 2 : icalBuddy

CLI macOS populaire pour lire les calendriers.

**Rejected because** : abandonné (dernier commit 2017), cassé sur macOS Sequoia, read-only uniquement — pas d'écriture.

### Option 3 : osascript / AppleScript

Automatisation macOS via le langage AppleScript.

**Rejected because** : langage fragile et verbeux, maintenance incertaine par Apple, erreurs cryptiques difficiles à déboguer, performances médiocres pour des opérations batch.

### Option 4 : khal + vdirsyncer

Suite CLI CalDAV populaire dans l'écosystème Linux.

**Rejected because** : authentification cassée avec plusieurs fournisseurs (Google OAuth non vérifié, iCloud 403 en écriture), Linux-first avec des bugs macOS non résolus depuis 2018, dépendance vdirsyncer à configurer et maintenir.

---

## Relations

- part_of calkit

## Observations

- [decision] Swift + EventKit retenu pour accès natif macOS sans auth (2026-03-16)
- [rejected] MCP par fournisseur — maintenance et maturité insuffisantes
- [rejected] icalBuddy — abandonné, cassé Sequoia, read-only
- [rejected] osascript — fragile, maintenance incertaine
- [rejected] khal+vdirsyncer — auth cassée multi-fournisseurs, Linux-first
