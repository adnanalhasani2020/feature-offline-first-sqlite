import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'voucher_proofs.dart' show maxVoucherProofBytes,voucherProofMime;

String? normalizeCatalogBarcode(String? raw) {
  final value=raw?.trim();
  return value!=null&&RegExp(r'^[A-Za-z0-9-]{1,64}$').hasMatch(value)?value:null;
}

Future<Uint8List?> captureCatalogImage() async {
  final file=await ImagePicker().pickImage(source:ImageSource.camera,
    maxWidth:1600,maxHeight:1600,imageQuality:85,requestFullMetadata:false);
  if(file==null)return null;
  final length=await file.length();
  if(length<=0||length>maxVoucherProofBytes)throw const FormatException('Invalid image size');
  final bytes=BytesBuilder(copy:false);
  await for(final chunk in file.openRead()){
    if(bytes.length+chunk.length>maxVoucherProofBytes)throw const FormatException('Invalid image size');
    bytes.add(chunk);
  }
  final value=bytes.takeBytes();
  if(value.length!=length||voucherProofMime(value)==null)throw const FormatException('Invalid image format');
  return value;
}

Future<String?> scanCatalogBarcode(BuildContext context)=>Navigator.of(context).push<String>(
  MaterialPageRoute(builder:(_)=>const CatalogBarcodeScanner()));

class CatalogBarcodeScanner extends StatefulWidget {
  const CatalogBarcodeScanner({super.key});
  @override
  State<CatalogBarcodeScanner> createState()=>_CatalogBarcodeScannerState();
}
class _CatalogBarcodeScannerState extends State<CatalogBarcodeScanner>{
  bool accepted=false,invalid=false;
  void detect(BarcodeCapture capture){
    if(!mounted||accepted||ModalRoute.of(context)?.isCurrent!=true)return;
    final values=capture.barcodes.map((b)=>normalizeCatalogBarcode(b.rawValue)).whereType<String>().toSet();
    if(values.length!=1){
      if(!invalid)setState(()=>invalid=true);
      return;
    }
    accepted=true;
    Navigator.of(context).pop(values.single);
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('مسح باركود الصنف')),
    body:SafeArea(child:Column(children:[
      Expanded(child:Stack(fit:StackFit.expand,children:[
        MobileScanner(onDetect:detect),
        IgnorePointer(child:Center(child:Container(
          width:240,height:130,decoration:BoxDecoration(
            border:Border.all(color:Colors.white,width:2),borderRadius:BorderRadius.circular(16)),
        ))),
      ])),
      Padding(padding:const EdgeInsets.all(16),child:Text(invalid?
        'وجّه الكاميرا إلى باركود واحد صالح فقط.':'ضع باركود العبوة داخل الإطار.')),
      TextButton(onPressed:()=>Navigator.of(context).pop(),child:const Text('العودة والإدخال يدوياً')),
    ])),
  );
}
