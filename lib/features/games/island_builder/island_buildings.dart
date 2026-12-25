import 'package:flutter/material.dart';

import '../../../core/constants/app_assets.dart';

class IslandBuildingSpec {
  const IslandBuildingSpec({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.categoryAr,
    required this.spriteAsset,
    required this.woodCost,
    required this.coinCost,
    required this.color,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final String categoryAr;
  final String spriteAsset;
  final int woodCost;
  final int coinCost;
  final Color color;

  int upgradeWoodCost(int currentLevel) => woodCost + currentLevel * 12;
  int upgradeCoinCost(int currentLevel) => coinCost + currentLevel * 15;
}

/// 7 Arabic/Islamic 3D architectural buildings mapped to vocabulary categories.
const List<IslandBuildingSpec> kIslandBuildings = [
  IslandBuildingSpec(
    id: 'cottage',
    titleAr: 'بيت القرية',
    titleEn: 'Village House',
    categoryAr: 'المنزل والعائلة',
    spriteAsset: AppAssets.buildingVillageHouse,
    woodCost: 15,
    coinCost: 10,
    color: Color(0xFFF59E0B),
  ),
  IslandBuildingSpec(
    id: 'windmill',
    titleAr: 'برج الرياح',
    titleEn: 'Wind Tower',
    categoryAr: 'الطبيعة والطقس',
    spriteAsset: AppAssets.buildingWindTower,
    woodCost: 20,
    coinCost: 15,
    color: Color(0xFF10B981),
  ),
  IslandBuildingSpec(
    id: 'zoo',
    titleAr: 'حديقة الحيوان',
    titleEn: 'Animal Park',
    categoryAr: 'الحيوانات',
    spriteAsset: AppAssets.buildingAnimalPark,
    woodCost: 25,
    coinCost: 20,
    color: Color(0xFF22C55E),
  ),
  IslandBuildingSpec(
    id: 'bakery',
    titleAr: 'السوق الشعبي',
    titleEn: 'Souq Market',
    categoryAr: 'الطعام والتسوق',
    spriteAsset: AppAssets.buildingSouqMarket,
    woodCost: 25,
    coinCost: 20,
    color: Color(0xFFFB7185),
  ),
  IslandBuildingSpec(
    id: 'harbor',
    titleAr: 'المرفأ والقارب',
    titleEn: 'Harbor Boat',
    categoryAr: 'السفر والأماكن',
    spriteAsset: AppAssets.buildingHarborBoat,
    woodCost: 30,
    coinCost: 25,
    color: Color(0xFF0EA5E9),
  ),
  IslandBuildingSpec(
    id: 'school_castle',
    titleAr: 'مدرسة القلعة',
    titleEn: 'Castle School',
    categoryAr: 'المدرسة والتعلم',
    spriteAsset: AppAssets.buildingCastleSchool,
    woodCost: 35,
    coinCost: 30,
    color: Color(0xFF8B5CF6),
  ),
  IslandBuildingSpec(
    id: 'observatory',
    titleAr: 'المرصد الفلكي',
    titleEn: 'Space Observatory',
    categoryAr: 'العلوم والفضاء',
    spriteAsset: AppAssets.buildingObservatory,
    woodCost: 45,
    coinCost: 40,
    color: Color(0xFF6366F1),
  ),
];

IslandBuildingSpec? findBuildingById(String id) {
  for (final b in kIslandBuildings) {
    if (b.id == id) return b;
  }
  return null;
}
