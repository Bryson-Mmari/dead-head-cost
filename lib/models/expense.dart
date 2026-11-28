import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

const uuid = Uuid();

enum Category{
  food,
  travel,
  entertainment,
  accessories,
  works,
  offerings,
  bribes
}

const categoryIcons ={
  Category.food: Icons.lunch_dining,
  Category.travel: Icons.flight_takeoff,
  Category.entertainment: Icons.movie,
  Category.works: Icons.work,
  Category.bribes: Icons.woman,
  Category.offerings: Icons.wallet_giftcard,
  Category.accessories: Icons.computer
};

class Expense{
  Expense({
    required this.title,
    required this.amount,
    required this.date,
    required this.category})
    : id = uuid.v4();

  final String id;
  final String title;
  final double amount;
  final DateTime date;
  final Category category;

  String get formattedDate{
    return date.toString();
  }
}