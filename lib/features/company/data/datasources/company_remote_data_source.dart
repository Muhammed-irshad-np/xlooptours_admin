import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/utils/network_timeout.dart';
import '../../../../core/utils/online_write.dart';
import '../models/company_model.dart';
import 'package:flutter/foundation.dart';

abstract class CompanyRemoteDataSource {
  Future<List<CompanyModel>> getCompanies();
  Future<CompanyModel?> getCompanyById(String id);

  /// What still uses the company, e.g. `['customers', 'invoices']`. Empty when
  /// nothing does and it is safe to delete.
  Future<List<String>> getCompanyLinks(String id);
  Future<void> insertCompany(CompanyModel company);
  Future<void> updateCompany(CompanyModel company);
  Future<void> deleteCompany(String id);
}

class CompanyRemoteDataSourceImpl implements CompanyRemoteDataSource {
  final FirebaseFirestore firestore;

  CompanyRemoteDataSourceImpl({required this.firestore});

  @override
  Future<List<CompanyModel>> getCompanies() async {
    List<CompanyModel> allCompanies = [];
    final Set<String> companyIds = {};

    try {
      // 1. Fetch from new 'companies' collection
      final companiesSnapshot = await firestore
          .collection('companies')
          .orderBy('companyName')
          .get();

      final newCompanies = companiesSnapshot.docs
          .map((doc) => CompanyModel.fromJson(doc.data()))
          .toList();

      for (var company in newCompanies) {
        if (!companyIds.contains(company.id)) {
          allCompanies.add(company);
          companyIds.add(company.id);
        }
      }

      // 2. Fetch from legacy 'customers' collection (to ensure no data is lost)
      final customersSnapshot = await firestore
          .collection('customers')
          .orderBy('companyName')
          .get();

      final oldCompanies = customersSnapshot.docs
          .map((doc) => CompanyModel.fromJson(doc.data()))
          .toList();

      for (var company in oldCompanies) {
        if (!companyIds.contains(company.id)) {
          allCompanies.add(company);
          companyIds.add(company.id);
        }
      }

      // Offline, Firestore answers from the copy on this device. When that
      // copy is empty it says nothing about whether companies exist.
      if (allCompanies.isEmpty &&
          (companiesSnapshot.metadata.isFromCache ||
              customersSnapshot.metadata.isFromCache)) {
        throw NetworkException();
      }

      allCompanies.sort((a, b) => a.companyName.compareTo(b.companyName));
      return allCompanies;
    } on NetworkException {
      rethrow;
    } catch (e) {
      debugPrint('Error fetching companies in datasource: $e');
      throw ServerException('Failed to fetch companies');
    }
  }

  @override
  Future<CompanyModel?> getCompanyById(String id) async {
    try {
      final doc = await firestore.collection('companies').doc(id).get();
      if (doc.exists) {
        return CompanyModel.fromJson(doc.data()!);
      }

      // Fallback check in customers
      final oldDoc = await firestore.collection('customers').doc(id).get();
      if (oldDoc.exists) {
        return CompanyModel.fromJson(oldDoc.data()!);
      }

      return null;
    } catch (e) {
      throw ServerException('Failed to fetch company by ID: $e');
    }
  }

  @override
  Future<List<String>> getCompanyLinks(String id) async {
    // Always ask the server: offline, the local copy may hold none of the
    // linked records and would make the company look safe to delete.
    Future<bool> linked(String collection, String field) async {
      final snapshot = await firestore
          .collection(collection)
          .where(field, isEqualTo: id)
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .withNetworkTimeout();
      return snapshot.docs.isNotEmpty;
    }

    try {
      // Offline, a query waits for the connection and the delete would then
      // go ahead by itself.
      await checkOnline(firestore);
      final found = await Future.wait([
        // Customers are stored in 'travelers'.
        linked('travelers', 'companyId'),
        linked('invoices', 'companyId'),
        // Older invoices only have the company under 'customerId'.
        linked('invoices', 'customerId'),
      ]);
      return [
        if (found[0]) 'customers',
        if (found[1] || found[2]) 'invoices',
      ];
    } on NetworkException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') throw NetworkException();
      throw ServerException('Could not check what uses this company: $e');
    }
  }

  @override
  Future<void> insertCompany(CompanyModel company) async {
    try {
      await writeOnline(
        firestore,
        (txn) => txn.set(
          firestore.collection('companies').doc(company.id),
          company.toJson(),
        ),
      );
    } on NetworkException {
      rethrow;
    } catch (e) {
      throw ServerException('Failed to insert company: $e');
    }
  }

  @override
  Future<void> updateCompany(CompanyModel company) async {
    try {
      await writeOnline(
        firestore,
        (txn) => txn.set(
          firestore.collection('companies').doc(company.id),
          company.toJson(),
        ),
      );
    } on NetworkException {
      rethrow;
    } catch (e) {
      throw ServerException('Failed to update company: $e');
    }
  }

  @override
  Future<void> deleteCompany(String id) async {
    try {
      await writeOnline(firestore, (txn) {
        txn.delete(firestore.collection('companies').doc(id));
        // Try delete from legacy as well
        txn.delete(firestore.collection('customers').doc(id));
      });
    } on NetworkException {
      rethrow;
    } catch (e) {
      throw ServerException('Failed to delete company: $e');
    }
  }
}
