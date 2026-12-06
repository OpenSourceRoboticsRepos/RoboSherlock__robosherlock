// Headless RoboSherlock demo driver (OSRR replication, not upstream).
// Loads an analysis engine, runs processOnce() N times on the bundled sample RGB-D frame and prints,
// per iteration, the pipeline time and the JSON object-hypothesis descriptions (ObjectDesignatorFactory).
#include <chrono>
#include <iostream>
#include <unistd.h>
#include <mongo/client/dbclient.h>
#include <ros/ros.h>
#include <robosherlock/flowcontrol/RSAggregateAnalysisEngine.h>
#include <robosherlock/queryanswering/ObjectDesignatorFactory.h>
#include <robosherlock/scene_cas.h>
#include <robosherlock/utils/common.h>

int main(int argc, char **argv)
{
  ros::init(argc, argv, "rs_replication_demo");
  std::string ae = argc > 1 ? argv[1] : "replication_demo";
  int iters = argc > 2 ? atoi(argv[2]) : 3;
  int status = 1;
  try
  {
    uima::ResourceManager &rm = uima::ResourceManager::createInstance("RoboSherlock");
    rm.setLoggingLevel(uima::LogStream::EnError);
    mongo::client::GlobalInstance instance;
    std::string aePath;
    if(!rs::common::getAEPaths(ae, aePath)) { std::cout << "[demo] AE not found: " << ae << std::endl; return 2; }
    std::cout << "[demo] analysis engine: " << aePath << std::endl;
    RSAggregateAnalysisEngine *engine = rs::createRSAggregateAnalysisEngine(aePath, false);
    std::vector<std::string> flow;
    engine->getCurrentAnnotatorFlow(flow);
    std::cout << "[demo] annotators (" << flow.size() << "):";
    for(auto &a : flow) std::cout << " " << a;
    std::cout << std::endl;
    size_t lastCount = 0;
    for(int i = 0; i < iters; ++i)
    {
      engine->resetCas();
      auto t0 = std::chrono::steady_clock::now();
      engine->processOnce();
      double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
      uima::CAS *cas = engine->getCas();
      rs::SceneCas sceneCas(*cas);
      rs::Scene scene = sceneCas.getScene();
      std::vector<rs::ObjectHypothesis> clusters;
      scene.identifiables.filter(clusters);
      std::vector<rs::Plane> planes;
      scene.annotations.filter(planes);
      std::vector<std::string> descr;
      rs::ObjectDesignatorFactory odf(cas, rs::ObjectDesignatorFactory::Mode::CLUSTER);
      odf.getObjectDesignators(descr);
      std::cout << "[demo] iteration " << i + 1 << ": pipeline " << ms << " ms, planes " << planes.size()
                << ", object hypotheses (clusters) " << clusters.size() << std::endl;
      if(i == iters - 1)
        for(size_t k = 0; k < descr.size(); ++k)
          std::cout << "[demo] cluster " << k << ": " << descr[k] << std::endl;
      lastCount = clusters.size();
    }
    std::cout << "[demo] RESULT: " << (lastCount > 0 ? "PASS" : "FAIL") << " (" << lastCount << " object hypotheses)" << std::endl;
    status = lastCount > 0 ? 0 : 1;
    // Unloading the annotator plugins at exit trips an ld.so assertion (dl-close.c: map->l_init_called)
    // in this UIMA/PCL build -> leave without running static destructors / dlclose.
    std::cout.flush();
    fflush(stdout);
    _exit(status);
  }
  catch(const std::exception &e) { std::cout << "[demo] exception: " << e.what() << std::endl; }
  catch(const uima::Exception &e) { std::cout << "[demo] UIMA exception: " << e << std::endl; }
  ros::shutdown();
  return status;
}
