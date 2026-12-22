// The boarding window includes the whole of minute 30 on either side.
const rideWindowEdge = Duration(minutes: 31);

class Reservation {
  final int id;
  final int hallAppointmentDataId;
  final String appointmentTime;
  final String resourceName;

  Reservation({
    required this.id,
    required this.hallAppointmentDataId,
    required this.appointmentTime,
    required this.resourceName,
  });

  factory Reservation.fromJson(Map<String, dynamic> json) {
    return Reservation(
      id: json['id'],
      hallAppointmentDataId: json['hall_appointment_data_id'],
      appointmentTime: json['appointment_tim'].trim(),
      resourceName: json['resource_name'],
    );
  }
}
