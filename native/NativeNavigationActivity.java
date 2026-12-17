package com.ridepilot.ridepilot;

import android.Manifest;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.content.Intent;
import android.content.Context;
import android.location.LocationManager;
import android.provider.Settings;
import androidx.appcompat.app.AlertDialog;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.*;
import java.util.ArrayList;
import java.util.List;
import android.os.Handler;
import android.os.Looper;
import androidx.annotation.NonNull;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;
import com.google.android.gms.maps.GoogleMap.CameraPerspective;
import com.google.android.libraries.navigation.NavigationApi;
import com.google.android.libraries.navigation.NavigationFragment;
import com.google.android.libraries.navigation.Navigator;
import com.google.android.libraries.navigation.ArrivalEvent;
import com.google.android.libraries.navigation.RoutingOptions;
import com.google.android.libraries.navigation.Waypoint;

/** Full-screen native map INSIDE the RidePilot APK, with RidePilot glass controls. */
public final class NativeNavigationActivity extends AppCompatActivity {
 public static volatile NativeNavigationActivity active;
 private final Handler ui=new Handler(Looper.getMainLooper());
 private FrameLayout overlayRoot;
 private TextView messageCard;
 private LinearLayout notificationRow;
 private ImageView brandIcon;
 private LinearLayout callRow;
 private TextView callerLabel;
 private int shownCallUid=-1;
 private Runnable dismissCard;
 private Navigator.ArrivalListener arrivalListener;
 private Navigator navigator;
 private final List<Waypoint> stops=new ArrayList<>();
 private Button addStopButton;
 private Button removeStopButton;
 private NavigationFragment map;
 private TextView status;
 private Button start;
 private LinearLayout bottom;
 private LinearLayout row;
 private Button expandButton;
 private TextView bleStatus;
 private boolean footerExpanded=true;
 private boolean routeReady=false;
 private boolean guiding=false;
 private boolean awaitingLocation=false;
 private boolean routePending=false;
 private double lat,lng;
 private String title;
 private int dp(int value){return (int)(value*getResources().getDisplayMetrics().density);}
 private GradientDrawable glass(){GradientDrawable bg=new GradientDrawable();bg.setColor(0xEB192D42);bg.setCornerRadius(dp(22));bg.setStroke(dp(1),0x6665A9D5);return bg;}
 private TextView text(String value,int size){TextView v=new TextView(this);v.setText(value);v.setTextColor(Color.WHITE);v.setTextSize(size);v.setGravity(Gravity.CENTER_VERTICAL);return v;}
 private Button button(String label){Button b=new Button(this);b.setText(label);b.setTextColor(Color.WHITE);b.setAllCaps(false);b.setBackground(glass());return b;}
 @Override public void onCreate(Bundle state){super.onCreate(state);getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  lat=getIntent().getDoubleExtra("lat",Double.NaN);lng=getIntent().getDoubleExtra("lng",Double.NaN);title=getIntent().getStringExtra("title");if(title==null)title="Destination";
  FrameLayout root=new FrameLayout(this);root.setBackgroundColor(0xFF0A1826);setContentView(root);
  overlayRoot=root;active=this;
  FrameLayout mapContainer=new FrameLayout(this);int mapId=View.generateViewId();mapContainer.setId(mapId);root.addView(mapContainer,new FrameLayout.LayoutParams(-1,-1));
  map=new NavigationFragment();getSupportFragmentManager().beginTransaction().replace(mapId,map).commitNow();
  // Small, non-interactive status pill in the upper-right; leave Google turn guidance visible.
  LinearLayout top=new LinearLayout(this);
  top.setGravity(Gravity.CENTER_VERTICAL | Gravity.END);
  top.setPadding(dp(10),dp(4),dp(10),dp(4));top.setBackground(glass());
  status=text("",11);status.setVisibility(View.GONE);
  bleStatus=text("ᛒ --",13);bleStatus.setSingleLine(true);top.addView(bleStatus);
  FrameLayout.LayoutParams tp=new FrameLayout.LayoutParams(-2,dp(34),Gravity.TOP|Gravity.RIGHT);
  tp.setMargins(0,dp(8),dp(10),0);root.addView(top,tp);
  refreshBleStatus();
  messageCard=text("",14);messageCard.setPadding(dp(14),dp(10),dp(14),dp(10));messageCard.setBackground(glass());messageCard.setVisibility(View.GONE);
  FrameLayout.LayoutParams np=new FrameLayout.LayoutParams(-1,-2,Gravity.TOP);np.setMargins(dp(14),dp(82),dp(14),0);root.addView(messageCard,np);
  messageCard.setOnClickListener(v->hideMessage());
  notificationRow=new LinearLayout(this);notificationRow.setGravity(Gravity.CENTER_VERTICAL);notificationRow.setPadding(dp(12),dp(7),dp(12),dp(7));notificationRow.setBackground(glass());notificationRow.setVisibility(View.GONE);
  brandIcon=new ImageView(this);notificationRow.addView(brandIcon,new LinearLayout.LayoutParams(dp(34),dp(34)));
  TextView cardText=text("",14);cardText.setId(View.generateViewId());LinearLayout.LayoutParams cardTextParams=new LinearLayout.LayoutParams(0,-2,1);cardTextParams.leftMargin=dp(10);notificationRow.addView(cardText,cardTextParams);
  FrameLayout.LayoutParams brandParams=new FrameLayout.LayoutParams(-1,-2,Gravity.TOP);brandParams.setMargins(dp(14),dp(82),dp(14),0);root.addView(notificationRow,brandParams);
  notificationRow.setOnClickListener(v->hideMessage());
  callRow=new LinearLayout(this);callRow.setOrientation(LinearLayout.VERTICAL);callRow.setPadding(dp(12),dp(10),dp(12),dp(10));callRow.setBackground(glass());callRow.setVisibility(View.GONE);
  callerLabel=text("Incoming call",17);callRow.addView(callerLabel);
  LinearLayout actions=new LinearLayout(this);actions.setOrientation(LinearLayout.HORIZONTAL);
  Button accept=button("Accept");Button reject=button("Reject");
  actions.addView(accept,new LinearLayout.LayoutParams(0,dp(50),1));actions.addView(reject,new LinearLayout.LayoutParams(0,dp(50),1));callRow.addView(actions);
  accept.setBackgroundColor(Color.rgb(24,148,78));reject.setBackgroundColor(Color.rgb(206,46,58));
  accept.setOnClickListener(v->{if(shownCallUid>=0&&BleService.Companion.getInstance()!=null)BleService.Companion.getInstance().sendCallAction(shownCallUid,0);});
  reject.setOnClickListener(v->{if(shownCallUid>=0&&BleService.Companion.getInstance()!=null)BleService.Companion.getInstance().sendCallAction(shownCallUid,1);});
  FrameLayout.LayoutParams cp=new FrameLayout.LayoutParams(-1,-2,Gravity.TOP);cp.setMargins(dp(14),dp(145),dp(14),0);root.addView(callRow,cp);
  bottom=new LinearLayout(this);bottom.setOrientation(LinearLayout.VERTICAL);bottom.setPadding(dp(8),dp(4),dp(8),dp(4));bottom.setBackground(glass());
  TextView destination=text(title,14);destination.setTypeface(null,Typeface.BOLD);destination.setMaxLines(1);destination.setVisibility(View.GONE);bottom.addView(destination);
  row=new LinearLayout(this);row.setOrientation(LinearLayout.HORIZONTAL);
  start=button("Start Ride");start.setEnabled(false);row.addView(start,new LinearLayout.LayoutParams(0,dp(42),1));
  Button overview=button("Overview");row.addView(overview,new LinearLayout.LayoutParams(0,dp(42),1));
  Button back=button("Back");row.addView(back,new LinearLayout.LayoutParams(0,dp(42),1));
  bottom.addView(row);
  LinearLayout stopsRow=new LinearLayout(this);stopsRow.setOrientation(LinearLayout.HORIZONTAL);
  addStopButton=button("+ Stop");removeStopButton=button("− Stop");removeStopButton.setEnabled(false);
  stopsRow.addView(addStopButton,new LinearLayout.LayoutParams(0,dp(38),1));
  stopsRow.addView(removeStopButton,new LinearLayout.LayoutParams(0,dp(38),1));
  bottom.addView(stopsRow);
  addStopButton.setOnClickListener(v->promptStop());
  removeStopButton.setOnClickListener(v->{if(!stops.isEmpty()){stops.remove(stops.size()-1);removeStopButton.setEnabled(!stops.isEmpty());calculate();}});
  expandButton=button("⌃  Controls");
  bottom.addView(expandButton,new LinearLayout.LayoutParams(-1,dp(36)));
  expandButton.setVisibility(View.GONE);
  expandButton.setOnClickListener(v->setFooterExpanded(!footerExpanded));
  FrameLayout.LayoutParams bp=new FrameLayout.LayoutParams(-1,-2,Gravity.BOTTOM);bp.setMargins(dp(8),0,dp(8),dp(0));root.addView(bottom,bp);
  back.setOnClickListener(v->finish());overview.setOnClickListener(v->{if(map!=null)map.showRouteOverview();});
  start.setOnClickListener(v->{if(!routeReady){retryRoute();return;}if(navigator==null)return;if(guiding){navigator.stopGuidance();guiding=false;start.setText("Start Ride");status.setText("Route preview • guidance stopped");setFooterExpanded(true);}else{navigator.startGuidance();guiding=true;start.setText("Stop Ride");status.setText("Navigation active • Google guidance");setFooterExpanded(false);}});
  if(Double.isNaN(lat)||Double.isNaN(lng)){status.setText("Invalid destination coordinates");return;}
  initialize();
 }
 public void showIncomingCall(int uid,int flags){runOnUiThread(()->{
  shownCallUid=uid;callerLabel.setText("Incoming call • Caller details loading");
  ((Button)((LinearLayout)callRow.getChildAt(1)).getChildAt(0)).setEnabled((flags&8)!=0);
  ((Button)((LinearLayout)callRow.getChildAt(1)).getChildAt(1)).setEnabled((flags&16)!=0);
  callRow.setVisibility(View.VISIBLE);
 });}
 public void updateCallerName(int uid,String name){runOnUiThread(()->{if(shownCallUid==uid&&name!=null&&!name.isEmpty())callerLabel.setText("Incoming call • "+name);});}
 public void dismissIncomingCall(int uid){runOnUiThread(()->{if(shownCallUid==uid){callRow.setVisibility(View.GONE);shownCallUid=-1;}});}
 public void showIncomingMessage(String app,String sender,String preview){
  runOnUiThread(()->{
   if(isFinishing()||isDestroyed()||messageCard==null)return;
   if(!app.equals("WhatsApp")&&!app.equals("Instagram"))return;
   String badge=app.equals("WhatsApp")?"● WA":"◎ IG";
   int icon=app.equals("WhatsApp")?R.drawable.ridepilot_whatsapp:R.drawable.ridepilot_instagram;
   brandIcon.setImageResource(icon);
   TextView label=(TextView)notificationRow.getChildAt(1);
   label.setText(sender+(preview.isEmpty()?"":"\n"+preview));
   notificationRow.setVisibility(View.VISIBLE);
   if(dismissCard!=null)ui.removeCallbacks(dismissCard);
   dismissCard=this::hideMessage;
   ui.postDelayed(dismissCard,10000);
  });
 }
 private void hideMessage(){if(notificationRow!=null)notificationRow.setVisibility(View.GONE);}
 private void setFooterExpanded(boolean expanded){
  footerExpanded=expanded;
  row.setVisibility(expanded?View.VISIBLE:View.GONE);
  expandButton.setVisibility(expanded?View.GONE:View.VISIBLE);
  expandButton.setText(expanded?"⌄  Hide":"⌃  Controls");
 }
 private void refreshBleStatus(){
  android.content.SharedPreferences prefs=getSharedPreferences("ridepilot_ble",MODE_PRIVATE);
  String state=prefs.getString("connection_status","Disconnected");
  int battery=prefs.getInt("battery_percent",-1);
  bleStatus.setText("ᛒ "+(state.startsWith("Connected")?"●":"○")+(battery>=0?"  "+battery+"%":" --"));
 }
 private boolean isDeviceLocationEnabled(){
  LocationManager lm=(LocationManager)getSystemService(Context.LOCATION_SERVICE);
  return lm!=null && lm.isLocationEnabled();
 }
 private void showLocationPrompt(String message){
  if(isFinishing()||isDestroyed())return;
  status.setText(message);
  new AlertDialog.Builder(this).setTitle("Enable device location")
    .setMessage("RidePilot has app permission, but Android's main Location/GPS switch may be off. Turn on Location and High accuracy, then return to RidePilot.")
    .setPositiveButton("Location settings",(d,w)->startActivity(new Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)))
    .setNegativeButton("Retry",(d,w)->retryRoute()).show();
 }
 private void retryRoute(){
  if(ContextCompat.checkSelfPermission(this,Manifest.permission.ACCESS_FINE_LOCATION)!=PackageManager.PERMISSION_GRANTED){
   ActivityCompat.requestPermissions(this,new String[]{Manifest.permission.ACCESS_FINE_LOCATION},71);return;
  }
  if(!isDeviceLocationEnabled()){awaitingLocation=true;showLocationPrompt("Android device Location is OFF. Enable it to calculate routes.");return;}
  if(navigator==null){initialize();return;}
  if(!routePending)calculate();
 }
 @Override protected void onResume(){super.onResume();if(bleStatus!=null)refreshBleStatus();if(awaitingLocation){awaitingLocation=false;getWindow().getDecorView().postDelayed(this::retryRoute,800);}}
 private void initialize(){
  if(ContextCompat.checkSelfPermission(this,Manifest.permission.ACCESS_FINE_LOCATION)!=PackageManager.PERMISSION_GRANTED){ActivityCompat.requestPermissions(this,new String[]{Manifest.permission.ACCESS_FINE_LOCATION},71);return;}
  if(!isDeviceLocationEnabled()){awaitingLocation=true;showLocationPrompt("Turn on Android Location/GPS in quick settings.");return;}
  NavigationApi.getNavigator(this,new NavigationApi.NavigatorListener(){
   @Override public void onNavigatorReady(@NonNull Navigator nav){if(isFinishing()||isDestroyed())return;navigator=nav;
    arrivalListener=new Navigator.ArrivalListener(){@Override public void onArrival(ArrivalEvent event){
     runOnUiThread(()->{
      if(event.isFinalDestination()){
       nav.stopGuidance();guiding=false;routeReady=false;
       start.setEnabled(false);setFooterExpanded(true);
       status.setText("Destination reached • Trip complete");
       new AlertDialog.Builder(NativeNavigationActivity.this).setTitle("Trip complete")
         .setMessage("You have reached your destination.")
         .setPositiveButton("Done",(d,w)->finish()).show();
      }else{
       status.setText("Stop reached • continuing to next destination");
       nav.continueToNextDestination();nav.startGuidance();
      }
     });
    }};
    nav.addArrivalListener(arrivalListener);
    status.setText("Google Navigation ready • calculating route");map.getMapAsync(googleMap->googleMap.followMyLocation(CameraPerspective.TILTED));calculate();}
   @Override public void onError(@NavigationApi.ErrorCode int code){if(!isFinishing())status.setText("Native navigation error "+code+" • check authorization/terms");}
  });
 }
 private void promptStop(){
  if(navigator==null){Toast.makeText(this,"Wait for navigation to initialize",Toast.LENGTH_SHORT).show();return;}
  // Conservative stop input for now. A Google Places/map picker is still required.
  LinearLayout fields=new LinearLayout(this);fields.setOrientation(LinearLayout.VERTICAL);fields.setPadding(dp(18),0,dp(18),0);
  EditText name=new EditText(this);name.setHint("Stop name");fields.addView(name);
  EditText latitude=new EditText(this);latitude.setHint("Latitude, e.g. 12.9716");latitude.setInputType(8194);fields.addView(latitude);
  EditText longitude=new EditText(this);longitude.setHint("Longitude, e.g. 77.5946");longitude.setInputType(8194);fields.addView(longitude);
  new AlertDialog.Builder(this).setTitle("Add intermediate stop").setView(fields)
   .setNegativeButton("Cancel",(d,w)->{})
   .setPositiveButton("Add stop",(d,w)->{
    try{double a=Double.parseDouble(latitude.getText().toString());double b=Double.parseDouble(longitude.getText().toString());
     if(a < -90||a > 90||b < -180||b > 180)throw new NumberFormatException();
     stops.add(Waypoint.builder().setLatLng(a,b).setTitle(name.getText().toString().trim().isEmpty()?"Stop":name.getText().toString()).build());
     removeStopButton.setEnabled(true);calculate();
    }catch(Exception ex){Toast.makeText(this,"Enter valid latitude and longitude",Toast.LENGTH_LONG).show();}
   }).show();
 }
 private void calculate(){
  if(routePending)return;
  if(!isDeviceLocationEnabled()){awaitingLocation=true;showLocationPrompt("Device Location is disabled. Please enable GPS.");return;}
  routePending=true;
  status.setText("Acquiring GPS and calculating route…");
  try{
   Waypoint waypoint=Waypoint.builder().setLatLng(lat,lng).setTitle(title).build();
   RoutingOptions options=new RoutingOptions();options.travelMode(RoutingOptions.TravelMode.TWO_WHEELER);
   List<Waypoint> route=new ArrayList<>(stops);route.add(waypoint);
   navigator.setDestinations(route,options).setOnResultListener(code->runOnUiThread(()->{
    routePending=false;
    if(code==Navigator.RouteStatus.LOCATION_DISABLED){awaitingLocation=true;showLocationPrompt("Android Location is switched off. Enable GPS and retry.");}
    else if(code==Navigator.RouteStatus.LOCATION_UNKNOWN){status.setText("Waiting for GPS fix. Move near a window or outdoors, then tap Retry.");start.setText("Retry GPS");start.setEnabled(true);}
    else if(code==Navigator.RouteStatus.OK){routeReady=true;start.setEnabled(true);status.setText("Route ready • review map then Start Ride");map.showRouteOverview();}
    else status.setText("Route unavailable: "+code+" • try another destination");
   }));
  }catch(Exception e){routePending=false;status.setText("Route error: "+e.getMessage());}
 }
 @Override public void onRequestPermissionsResult(int code,@NonNull String[] p,@NonNull int[] result){super.onRequestPermissionsResult(code,p,result);if(code==71&&result.length>0&&result[0]==PackageManager.PERMISSION_GRANTED)initialize();else status.setText("Location permission required");}
 @Override public void onDestroy(){if(active==this)active=null;if(dismissCard!=null)ui.removeCallbacks(dismissCard);if(navigator!=null){if(arrivalListener!=null)navigator.removeArrivalListener(arrivalListener);if(guiding)navigator.stopGuidance();}super.onDestroy();}
}
