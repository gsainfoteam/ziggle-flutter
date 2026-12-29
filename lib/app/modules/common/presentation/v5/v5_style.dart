import 'package:flutter/widgets.dart';

abstract final class V5 {
  static const white = Color(0xffffffff);
  static const gray50 = Color(0xfff8f8f8);
  static const gray100 = Color(0xfff2f2f2);
  static const gray200 = Color(0xffeaeaea);
  static const gray300 = Color(0xffd6d6d6);
  static const gray400 = Color(0xffb3b3b3);
  static const gray500 = Color(0xff959595);
  static const gray600 = Color(0xff717171);
  static const gray900 = Color(0xff303030);
  static const orange50 = Color(0xfffff1eb);
  static const orange500 = Color(0xffff4500);

  static const categoryAcademicBg = Color(0xffe6eeff);
  static const categoryAcademicFg = Color(0xff1746b8);
  static const categoryHouseBg = Color(0xffefe8ff);
  static const categoryHouseFg = Color(0xff5b2bb5);
  static const categoryRecruitBg = Color(0xffdff6e8);
  static const categoryRecruitFg = Color(0xff08683a);
  static const categoryEventBg = Color(0xffffe6f2);
  static const categoryEventFg = Color(0xffa3195f);
  static const categoryGeneralBg = Color(0xfffff3cc);
  static const categoryGeneralFg = Color(0xff7a5200);

  static const card = BoxDecoration(
    color: white,
    borderRadius: BorderRadius.all(Radius.circular(15)),
    border: Border.fromBorderSide(BorderSide(color: gray200)),
  );

  static const title25 = _Text(25, FontWeight.w600, null);
  static const author18 = _Text(18, FontWeight.w500);
  static const body18 = _Text(18, FontWeight.w400, 1.4);
  static const button15 = _Text(15, FontWeight.w700, null);
  static const label15Semi = _Text(15, FontWeight.w600, null);
  static const title20 = _Text(20, FontWeight.w700, 1.4);
  static const title18 = _Text(18, FontWeight.w700, 1.4);
  static const nav17 = _Text(17, FontWeight.w700, null);
  static const label16Semi = _Text(16, FontWeight.w600);
  static const title16Medium = _Text(16, FontWeight.w500, 1.45);
  static const label16 = _Text(16, FontWeight.w400);
  static const body15 = _Text(15, FontWeight.w400, 1.65);
  static const label14Bold = _Text(14, FontWeight.w700);
  static const tag14 = _Text(14, FontWeight.w600, 17 / 14);
  static const label14 = _Text(14, FontWeight.w500);
  static const body14 = _Text(14, FontWeight.w400);
  static const tag13 = _Text(13, FontWeight.w600, 16 / 13);
  static const caption13 = _Text(13, FontWeight.w400);
  static const chip12 = _Text(12, FontWeight.w700, null);
  static const badge11 = _Text(11, FontWeight.w500, null);
  static const caption12 = _Text(12, FontWeight.w400);
}

class _Text extends TextStyle {
  const _Text(double size, FontWeight weight, [double? lineHeight = 1.5])
    : super(
        fontFamily: 'Pretendard',
        fontWeight: weight,
        fontSize: size,
        color: V5.gray900,
        height: lineHeight,
        letterSpacing: -size / 100,
        leadingDistribution: TextLeadingDistribution.even,
      );
}
