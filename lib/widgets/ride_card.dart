import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import '../utils/theme.dart';

class RideCard extends StatelessWidget {
  final String rideId;
  final String driverName;
  final double rating;
  final String from;
  final String to;
  final int seatsLeft;
  final double price;
  final String time;
  final VoidCallback onTap;
  final String? driverProfilePictureUrl;

  const RideCard({
    super.key,
    required this.rideId,
    required this.driverName,
    required this.rating,
    required this.from,
    required this.to,
    required this.seatsLeft,
    required this.price,
    required this.time,
    required this.onTap,
    this.driverProfilePictureUrl,
  });

  Widget _buildAvatar() {
    final hasPhoto =
        driverProfilePictureUrl != null && driverProfilePictureUrl!.isNotEmpty;

    if (!hasPhoto) {
      return CircleAvatar(
        radius: 24,
        backgroundColor: AppColors.primary,
        child: Text(
          driverName[0].toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: 24,
      backgroundColor: AppColors.primary,
      child: ClipOval(
        child: CachedNetworkImage(
          key: ValueKey(driverProfilePictureUrl),
          imageUrl: driverProfilePictureUrl!,
          fit: BoxFit.cover,
          width: 48,
          height: 48,
          httpHeaders: const {
            'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
          },
          placeholder: (context, url) => Text(
            driverName[0].toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          errorWidget: (context, url, error) {
            debugPrint('RideCard image error: $error');
            return Text(
              driverName[0].toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance
          .ref()
          .child('rides/$rideId/seatsLeft')
          .onValue,
      builder: (context, snapshot) {
        int liveSeats = seatsLeft;
        if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
          liveSeats = (snapshot.data!.snapshot.value as num).toInt();
        }

        final bool isFull = liveSeats == 0;

        final chipColor = isFull ? Colors.red[100] : Colors.orange[100];
        final textColor = isFull ? Colors.red[800] : Colors.orange[800];
        final seatLabel = isFull
            ? 'Full'
            : '$liveSeats Seat${liveSeats > 1 ? 's' : ''} Left';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: isFull ? 1 : 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: isFull
                ? BorderSide(color: Colors.red.shade200, width: 1)
                : BorderSide.none,
          ),
          child: InkWell(
            onTap: isFull ? null : onTap, // disable tap if full
            borderRadius: BorderRadius.circular(12),
            child: Opacity(
              opacity: isFull ? 0.6 : 1.0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _buildAvatar(),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      driverName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Row(
                                    children: [
                                      const Icon(Icons.star,
                                          size: 16, color: Colors.amber),
                                      Text(' $rating',
                                          style:
                                          const TextStyle(fontSize: 13)),
                                    ],
                                  ),
                                  const SizedBox(width: 8),
                                  Text(time,
                                      style: const TextStyle(fontSize: 12)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.location_on,
                                      size: 16, color: Colors.green),
                                  const SizedBox(width: 2),
                                  Expanded(
                                    child: Text(
                                      from,
                                      style: const TextStyle(fontSize: 12),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  const Icon(Icons.flag,
                                      size: 16, color: Colors.red),
                                  const SizedBox(width: 2),
                                  Expanded(
                                    child: Text(
                                      to,
                                      style: const TextStyle(fontSize: 12),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Chip(
                          avatar: Icon(Icons.event_seat,
                              size: 16, color: textColor),
                          label: Text(
                            seatLabel,
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          backgroundColor: chipColor,
                          padding: EdgeInsets.zero,
                        ),
                        Text(
                          '₱${price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                    // "Ride Full" banner
                    if (isFull) ...[
                      const SizedBox(height: 4),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.red[50],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.block, size: 14, color: Colors.red),
                            SizedBox(width: 6),
                            Text(
                              'This ride is full — no seats available',
                              style: TextStyle(
                                  color: Colors.red,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}